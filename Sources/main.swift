import AppKit

let arguments = Array(CommandLine.arguments.dropFirst())
switch arguments.first {
case "--self-test": exit(SelfTest.run())
case "--login": exit(LoginItem.command(arguments.dropFirst().first))
case "--list": exit(Tools.list(query: arguments.dropFirst().joined(separator: " ")))
case "--pictures" where arguments.count == 2: exit(Tools.pictures(into: URL(fileURLWithPath: arguments[1], isDirectory: true)))
default: break
}

// A second copy would fight over the shortcut.
if NSRunningApplication.runningApplications(withBundleIdentifier: AppDelegate.bundleIdentifier).contains(where: { $0 != .current }) { exit(0) }

let app = NSApplication.shared
let delegate = AppDelegate()
app.setActivationPolicy(.accessory)
app.delegate = delegate
app.run()
