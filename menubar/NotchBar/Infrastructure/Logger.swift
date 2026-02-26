import OSLog

enum AppLogger {
    static let app = Logger(subsystem: "com.notchbar.app", category: "app")
    static let menuBar = Logger(subsystem: "com.notchbar.app", category: "menubar")
    static let network = Logger(subsystem: "com.notchbar.app", category: "network")
    static let permissions = Logger(subsystem: "com.notchbar.app", category: "permissions")
    static let settings = Logger(subsystem: "com.notchbar.app", category: "settings")
    static let injector = Logger(subsystem: "com.notchbar.app", category: "injector")
}
