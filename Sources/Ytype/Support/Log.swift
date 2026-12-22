import os

/// Unified-log diagnostics. View with: `log stream --predicate 'subsystem == "com.rishabhpandya.ytype"'`
enum DebugLog {
    private static let logger = Logger(subsystem: "com.rishabhpandya.ytype", category: "app")

    static func log(_ message: String) {
        logger.info("\(message, privacy: .public)")
    }
}
