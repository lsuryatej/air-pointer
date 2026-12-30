import AppKit

/// Permission to move the pointer and read where controls are.
///
/// macOS 27.3 split it in two. The Accessibility list now only takes apps Apple has
/// approved. Others go under System & App Protection Override, where macOS no longer
/// shows a prompt of its own, so the page has to be opened for people.
enum Control {
    // Being trusted is not enough there: it is also true when only some apps may be
    // controlled, and then the pointer cannot be moved.
    static var isAllowed: Bool { AXIsProcessTrusted() && CGPreflightPostEventAccess() }

    static var isSplit: Bool { if #available(macOS 27.3, *) { true } else { false } }

    static var name: String { isSplit ? "System & App Protection Override" : "Accessibility" }
    static var how: String {
        isSplit
            ? "Lets it move the pointer and click. In Settings, click +, choose Air Pointer, then Override System Protections."
            : "Moves the pointer, clicks, and finds buttons to snap to."
    }

    static func ask() {
        // On older versions this shows the prompt, and it adds the app to the list.
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
        guard isSplit else { return }
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
}
