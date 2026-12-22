import AppKit

#if DEBUG
if let i = CommandLine.arguments.firstIndex(of: "--snapshot"), i + 1 < CommandLine.arguments.count {
    MainActor.assumeIsolated { SelfTest.snapshots(to: CommandLine.arguments[i + 1]) }
    exit(0)
}
if CommandLine.arguments.contains("--selftest") {
    Task {
        await SelfTest.run()
        print(SelfTest.failures == 0 ? "ALL PASSED" : "\(SelfTest.failures) FAILED")
        exit(SelfTest.failures == 0 ? 0 : 1)
    }
    RunLoop.main.run()
}
#endif

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
