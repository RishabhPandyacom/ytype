import AppKit

/// Watches the right Option key system-wide.
/// Tap toggles dictation; press-and-hold works as push-to-talk
/// (recording stops when the key is released after `holdThreshold`).
final class HotkeyMonitor {
    var onPress: (() -> Void)?       // right Option went down
    var onHoldRelease: (() -> Void)? // released after a long hold
    var onEscape: (() -> Void)?      // Esc pressed anywhere

    private let holdThreshold: TimeInterval = 0.8
    private var pressStart: Date?
    private var monitors: [Any] = []

    private static let rightOptionKeyCode: UInt16 = 61
    private static let escapeKeyCode: UInt16 = 53

    /// Global monitors registered before Accessibility was granted never fire;
    /// call this after a grant to re-register them.
    func restart() {
        for m in monitors { NSEvent.removeMonitor(m) }
        monitors.removeAll()
        start()
    }

    func start() {
        if let m = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged, handler: { [weak self] e in
            self?.handleFlags(e)
        }) { monitors.append(m) }
        monitors.append(NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] e in
            self?.handleFlags(e)
            return e
        } as Any)
        if let m = NSEvent.addGlobalMonitorForEvents(matching: .keyDown, handler: { [weak self] e in
            if e.keyCode == Self.escapeKeyCode { self?.onEscape?() }
        }) { monitors.append(m) }
        monitors.append(NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            if e.keyCode == Self.escapeKeyCode { self?.onEscape?() }
            return e
        } as Any)
    }

    private func handleFlags(_ event: NSEvent) {
        guard event.keyCode == Self.rightOptionKeyCode else { return }
        let isDown = event.modifierFlags.contains(.option)
        if isDown {
            pressStart = Date()
            onPress?()
        } else {
            if let start = pressStart, Date().timeIntervalSince(start) >= holdThreshold {
                onHoldRelease?()
            }
            pressStart = nil
        }
    }
}
