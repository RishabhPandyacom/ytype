import AppKit
import AVFoundation
import ServiceManagement
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private let controller = DictationController()
    private let hotkey = HotkeyMonitor()

    private var statusLine: NSMenuItem!
    private var engineLine: NSMenuItem!
    private var retryModelItem: NSMenuItem!
    private var toggleItem: NSMenuItem!
    private var loginItem: NSMenuItem!
    private var soundItem: NSMenuItem!
    private var spaceItem: NSMenuItem!
    private var accessibilityItem: NSMenuItem!
    private var onboardingWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupStatusItem()

        controller.onStateChange = { [weak self] state in
            self?.refreshIcon(for: state)
        }

        hotkey.onPress = { [weak self] in self?.controller.toggle() }
        hotkey.onHoldRelease = { [weak self] in self?.controller.stopIfRecording() }
        hotkey.onEscape = { [weak self] in self?.controller.cancel() }
        hotkey.start()

        watchForAccessibilityGrant()
        if !UserDefaults.standard.bool(forKey: "didOnboard") || !AXIsProcessTrusted()
            || AVCaptureDevice.authorizationStatus(for: .audio) != .authorized {
            showOnboarding()
        }

        // Load Parakeet (downloads ~600MB on first run) and keep Apple's
        // engine warm as the fallback until it's ready.
        Task.detached(priority: .utility) {
            try? await Transcriber.ensureModelInstalled()
        }
        Task {
            await ParakeetEngine.shared.prepare()
        }

        controller.onInsertBlocked = { [weak self] in
            self?.showAccessibilityHelp()
        }
    }

    private var didShowAccessibilityHelp = false
    private func showAccessibilityHelp() {
        guard !didShowAccessibilityHelp else { return }
        didShowAccessibilityHelp = true
        let alert = NSAlert()
        alert.messageText = "Ytype can't type your text yet"
        alert.informativeText = """
        Your dictation was transcribed and is on the clipboard — press ⌘V to paste it.

        To let Ytype type automatically, enable it under \
        System Settings → Privacy & Security → Accessibility. \
        If Ytype is already listed, remove it with the − button and re-add it \
        (the entry goes stale when the app is updated).
        """
        alert.addButton(withTitle: "Open Accessibility Settings")
        alert.addButton(withTitle: "Later")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            openAccessibilitySettings()
        }
    }

    // MARK: - Status item & menu

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        refreshIcon(for: .idle)

        let menu = NSMenu()
        menu.delegate = self

        statusLine = NSMenuItem(title: "Ready — tap Right ⌥ to dictate", action: nil, keyEquivalent: "")
        statusLine.isEnabled = false
        menu.addItem(statusLine)

        engineLine = NSMenuItem(title: "Engine: —", action: nil, keyEquivalent: "")
        engineLine.isEnabled = false
        menu.addItem(engineLine)

        retryModelItem = NSMenuItem(title: "Retry Parakeet Download…",
                                    action: #selector(retryParakeetDownload), keyEquivalent: "")
        retryModelItem.target = self
        retryModelItem.isHidden = true
        menu.addItem(retryModelItem)

        toggleItem = NSMenuItem(title: "Start Dictation", action: #selector(toggleDictation), keyEquivalent: "")
        toggleItem.target = self
        menu.addItem(toggleItem)

        menu.addItem(.separator())

        accessibilityItem = NSMenuItem(title: "⚠️ Grant Accessibility Access…",
                                       action: #selector(openAccessibilitySettings), keyEquivalent: "")
        accessibilityItem.target = self
        menu.addItem(accessibilityItem)

        loginItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        loginItem.target = self
        menu.addItem(loginItem)

        soundItem = NSMenuItem(title: "Sound Effects", action: #selector(toggleSounds), keyEquivalent: "")
        soundItem.target = self
        menu.addItem(soundItem)

        spaceItem = NSMenuItem(title: "Append Space After Text", action: #selector(toggleSpace), keyEquivalent: "")
        spaceItem.target = self
        menu.addItem(spaceItem)

        menu.addItem(.separator())

        let setup = NSMenuItem(title: "Setup…", action: #selector(showSetup), keyEquivalent: "")
        setup.target = self
        menu.addItem(setup)

        let about = NSMenuItem(title: "About Ytype", action: #selector(showAbout), keyEquivalent: "")
        about.target = self
        menu.addItem(about)

        let quit = NSMenuItem(title: "Quit Ytype", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)

        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        let trusted = AXIsProcessTrusted()
        accessibilityItem.isHidden = trusted

        switch controller.state {
        case .idle:
            statusLine.title = trusted ? "Ready — tap Right ⌥ to dictate"
                                       : "Hotkey needs Accessibility access"
            toggleItem.title = "Start Dictation"
        case .recording:
            statusLine.title = "Listening… tap Right ⌥ or Esc"
            toggleItem.title = "Stop Dictation"
        case .processing:
            statusLine.title = "Transcribing…"
            toggleItem.title = "Stop Dictation"
        }

        switch ParakeetEngine.shared.status {
        case .ready:
            engineLine.title = "Engine: Parakeet 0.6B ✓"
            retryModelItem.isHidden = true
        case .downloading:
            engineLine.title = "Engine: Apple (Parakeet loading…)"
            retryModelItem.isHidden = true
        case .idle:
            engineLine.title = "Engine: Apple"
            retryModelItem.isHidden = true
        case .failed:
            engineLine.title = "Engine: Apple (Parakeet unavailable)"
            retryModelItem.isHidden = false
        }

        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        soundItem.state = controller.soundEffects ? .on : .off
        spaceItem.state = controller.appendSpace ? .on : .off
    }

    @objc private func retryParakeetDownload() {
        Task { await ParakeetEngine.shared.prepare() }
    }

    /// The Y mark as a template image, so it follows the menu bar's light/dark tint.
    private static func menuIcon(dots: Bool) -> NSImage {
        let img = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            let p = NSBezierPath()
            p.lineWidth = 2.3
            p.lineCapStyle = .round
            p.lineJoinStyle = .round
            p.move(to: NSPoint(x: 3.6, y: 14.2)); p.line(to: NSPoint(x: 9, y: 8.6)); p.line(to: NSPoint(x: 14.4, y: 14.2))
            p.move(to: NSPoint(x: 9, y: 8.6)); p.line(to: NSPoint(x: 9, y: 3.2))
            NSColor.black.setStroke()
            p.stroke()
            if dots {
                for (x, h) in [(12.4, 3.0), (14.6, 5.0), (16.6, 3.0)] as [(CGFloat, CGFloat)] {
                    NSBezierPath(roundedRect: NSRect(x: x - 0.6, y: 5.2 - h / 2, width: 1.2, height: h), xRadius: 0.6, yRadius: 0.6).fill()
                }
            }
            return true
        }
        img.isTemplate = true
        return img
    }

    private func refreshIcon(for state: DictationController.State) {
        guard let button = statusItem.button else { return }
        switch state {
        case .idle:
            button.image = Self.menuIcon(dots: false)
            button.contentTintColor = nil
        case .recording:
            button.image = Self.menuIcon(dots: true)
            button.contentTintColor = .systemRed
        case .processing:
            button.image = Self.menuIcon(dots: true)
            button.contentTintColor = nil
        }
        button.image?.accessibilityDescription = "Ytype"
    }

    // MARK: - Actions

    @objc private func toggleDictation() {
        controller.toggle()
    }

    @objc private func toggleLaunchAtLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn't change Launch at Login"
            alert.informativeText = "\(error.localizedDescription)\n\nMake sure Ytype.app is in /Applications."
            alert.runModal()
        }
    }

    @objc private func toggleSounds() {
        UserDefaults.standard.set(!controller.soundEffects, forKey: "soundEffects")
    }

    @objc private func toggleSpace() {
        UserDefaults.standard.set(!controller.appendSpace, forKey: "appendSpace")
    }

    @objc private func showAbout() {
        let alert = NSAlert()
        alert.messageText = "Ytype 1.0"
        alert.informativeText = """
        Fast, private, on-device dictation for macOS.

        Made by Rishabh Pandya.

        Speech recognition: NVIDIA Parakeet-TDT 0.6B v2 (CC-BY-4.0), \
        running locally via FluidAudio (Apache-2.0). No audio ever leaves this Mac.
        """
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    @objc private func openAccessibilitySettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        NSWorkspace.shared.open(url)
    }

    /// The global hotkey monitor is dead if it was registered before
    /// Accessibility was granted — poll until granted, then re-register.
    private var axWatchTimer: Timer?
    private func watchForAccessibilityGrant() {
        guard !AXIsProcessTrusted() else { return }
        axWatchTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            guard AXIsProcessTrusted() else { return }
            Task { @MainActor in
                guard let self else { return }
                self.axWatchTimer?.invalidate()
                self.axWatchTimer = nil
                self.hotkey.restart()
                NSLog("Ytype: Accessibility granted — hotkey re-registered")
            }
        }
    }

    // MARK: - Onboarding

    @objc private func showSetup() { showOnboarding() }

    private func showOnboarding() {
        if let w = onboardingWindow { bring(w); return }
        let w = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        w.isReleasedWhenClosed = false
        w.backgroundColor = NSColor(hex: 0x07080a)
        w.appearance = NSAppearance(named: .darkAqua)
        w.contentView = NSHostingView(rootView: OnboardingView { [weak self] in self?.finishOnboarding() })
        w.center()
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { [weak self] _ in
            self?.onboardingWindow = nil
            NSApp.setActivationPolicy(.accessory)
        }
        onboardingWindow = w
        NSApp.setActivationPolicy(.regular)
        bring(w)
    }

    private func bring(_ w: NSWindow) {
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
    }

    private func finishOnboarding() {
        UserDefaults.standard.set(true, forKey: "didOnboard")
        // Always on: dictation has to be there the moment you reach for it.
        if SMAppService.mainApp.status != .enabled { try? SMAppService.mainApp.register() }
        hotkey.restart()
        onboardingWindow?.close()
    }
}
