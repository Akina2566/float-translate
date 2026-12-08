import AppKit

let application = NSApplication.shared
let arguments = CommandLine.arguments

if let index = arguments.firstIndex(of: "--preview"), index + 1 < arguments.count {
    MainActor.assumeIsolated { PreviewRunner.run(directory: arguments[index + 1]) }
    exit(0)
}

if let index = arguments.firstIndex(of: "--selftest"), index + 1 < arguments.count {
    let reportPath = arguments[index + 1]
    application.setActivationPolicy(.accessory)
    Task { @MainActor in
        await SelfTest.run(reportPath: reportPath)
        exit(0)
    }
    application.run()
}

let delegate = MainActor.assumeIsolated { AppDelegate() }
application.delegate = delegate
application.setActivationPolicy(.accessory)
application.run()
