import AVFoundation
import SwiftUI

/// Drives the first-run checklist. Polls, because macOS gives no callback when the
/// user flips a switch in System Settings.
final class OnboardingModel: ObservableObject {
    @Published var micGranted = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    @Published var micDenied = AVCaptureDevice.authorizationStatus(for: .audio) == .denied
    @Published var accessibilityGranted = AXIsProcessTrusted()
    private var timer: Timer?

    func start() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.refresh() }
    }

    func stop() { timer?.invalidate(); timer = nil }

    func refresh() {
        let mic = AVCaptureDevice.authorizationStatus(for: .audio)
        micGranted = mic == .authorized
        micDenied = mic == .denied || mic == .restricted
        accessibilityGranted = AXIsProcessTrusted()
    }

    var ready: Bool { micGranted && accessibilityGranted }

    func requestMic() {
        if micDenied {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!)
        } else {
            AVCaptureDevice.requestAccess(for: .audio) { [weak self] _ in DispatchQueue.main.async { self?.refresh() } }
        }
    }

    func requestAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
}

struct OnboardingView: View {
    @StateObject private var model = OnboardingModel()
    @ObservedObject private var parakeet = ParakeetEngine.shared
    var onDone: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable().frame(width: 72, height: 72)
                    .shadow(color: UI.accent.opacity(0.35), radius: 18, y: 6)
                Text("Welcome to Ytype")
                    .font(.system(size: 22, weight: .semibold)).foregroundStyle(UI.ink)
                Text("Tap a key, say it, and it's typed. Everything stays on your Mac.")
                    .font(.system(size: 13)).foregroundStyle(UI.mute)
            }
            .padding(.top, 38).padding(.bottom, 26)

            VStack(spacing: 10) {
                StepRow(symbol: "mic.fill", title: "Microphone", detail: "So Ytype can hear you.",
                        state: model.micGranted ? .done : .action(model.micDenied ? "Open Settings" : "Allow", model.requestMic))
                StepRow(symbol: "keyboard", title: "Accessibility", detail: "The Right ⌥ hotkey, and typing into apps.",
                        state: model.accessibilityGranted ? .done : .action("Open Settings", model.requestAccessibility))
                StepRow(symbol: "cpu", title: "Voice model", detail: modelDetail, state: modelState)
            }
            .padding(.horizontal, 28)

            Spacer(minLength: 18)

            VStack(spacing: 14) {
                HStack(spacing: 8) {
                    Text("Then, anywhere:").font(.system(size: 12.5)).foregroundStyle(UI.mute)
                    Keycap("Right ⌥")
                    Text("to start and stop").font(.system(size: 12.5)).foregroundStyle(UI.mute)
                }
                Button(action: onDone) {
                    Text(model.ready ? "Start dictating" : "Finish the steps above")
                        .font(.system(size: 13.5, weight: .semibold))
                        .frame(maxWidth: .infinity).frame(height: 38)
                        .foregroundStyle(model.ready ? Color.black : UI.mute)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(model.ready ? AnyShapeStyle(LinearGradient(colors: [.white, Color(hex: 0xdfe6ee)], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Color.white.opacity(0.06))))
                        .shadow(color: UI.accent.opacity(model.ready ? 0.3 : 0), radius: 12, y: 2)
                }
                .buttonStyle(.plain).disabled(!model.ready)
            }
            .padding(.horizontal, 28).padding(.bottom, 26)
        }
        .frame(width: 480, height: 560)
        .background(
            ZStack {
                UI.canvas
                RadialGradient(colors: [UI.accent.opacity(0.18), .clear], center: .init(x: 0.3, y: 0), startRadius: 0, endRadius: 320)
                RadialGradient(colors: [UI.violet.opacity(0.14), .clear], center: .init(x: 0.8, y: 0), startRadius: 0, endRadius: 280)
            }
        )
        .environment(\.colorScheme, .dark)
        .onAppear { model.start() }
        .onDisappear { model.stop() }
    }

    private var modelDetail: String {
        switch parakeet.status {
        case .ready: return "Parakeet 0.6B is loaded. Runs on the Neural Engine."
        case .failed: return "Couldn't download. Ytype uses Apple's engine meanwhile."
        default: return parakeet.phase.isEmpty ? "Downloads once (about 600 MB)." : parakeet.phase
        }
    }

    private var modelState: StepRow.State {
        switch parakeet.status {
        case .ready: return .done
        case .failed: return .action("Retry") { Task { await ParakeetEngine.shared.prepare() } }
        case .downloading: return .progress(parakeet.progress)
        case .idle: return .progress(0)
        }
    }
}

private struct StepRow: View {
    enum State { case done, action(String, () -> Void), progress(Double) }
    let symbol: String
    let title: String
    let detail: String
    let state: State

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .medium))
                .frame(width: 38, height: 38)
                .foregroundStyle(UI.ink)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.07)))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(UI.ink)
                Text(detail).font(.system(size: 12)).foregroundStyle(UI.mute).lineLimit(2)
                if case .progress(let f) = state {
                    ProgressView(value: f).progressViewStyle(.linear).tint(UI.accent).padding(.top, 3)
                }
            }
            Spacer(minLength: 8)
            switch state {
            case .done:
                Image(systemName: "checkmark.circle.fill").font(.system(size: 18)).foregroundStyle(UI.green)
            case .action(let label, let run):
                Button(action: run) {
                    Text(label).font(.system(size: 12, weight: .medium)).padding(.horizontal, 12).frame(height: 28)
                        .foregroundStyle(UI.ink)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.1)))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
                }.buttonStyle(.plain)
            case .progress:
                EmptyView()
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(LinearGradient(colors: [Color.white.opacity(0.06), Color.white.opacity(0.02)], startPoint: .top, endPoint: .bottom))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.22), Color.white.opacity(0.05)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
        )
    }
}

struct Keycap: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text)
            .font(.system(size: 11.5, weight: .semibold)).foregroundStyle(UI.ink)
            .padding(.horizontal, 7).frame(height: 22)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.white.opacity(0.1)))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
    }
}
