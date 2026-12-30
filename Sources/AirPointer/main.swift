import AppKit

// Tools for building and testing. None of them open the camera or move the pointer.
let arguments = CommandLine.arguments
if arguments.count > 2, let tool = Tools(rawValue: arguments[1]) {
    MainActor.assumeIsolated { tool.run(arguments[2]) }
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
