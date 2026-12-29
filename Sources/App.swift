import AppKit
import Carbon
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    static let bundleIdentifier = "local.kai.foldersearch"
    private let search = SearchController()
    private lazy var hotKey = HotKey(keyCode: kVK_ANSI_S, modifiers: cmdKey) { [weak self] in self?.search.toggle() }
    private static let opensTopChatKey = "opensTopChat"
    private let topChatSwitch = NSMenuItem(title: "Clicking a Folder Opens Its Top Chat", action: #selector(switchTopChat), keyEquivalent: "")
    private static let opensAtPointerKey = "opensAtPointer"
    private let pointerSwitch = NSMenuItem(title: "Open at the Mouse Pointer", action: #selector(switchPointer), keyEquivalent: "")
    private let loginSwitch = NSMenuItem(title: "Start at Login", action: #selector(switchLogin), keyEquivalent: "")
    private let shortcutLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        search.model.opensTopChat = UserDefaults.standard.object(forKey: Self.opensTopChatKey) as? Bool ?? true
        search.opensAtPointer = UserDefaults.standard.object(forKey: Self.opensAtPointerKey) as? Bool ?? true
        addMenuBarItem()
        NSApp.mainMenu = Self.editMenu()
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(frontAppChanged), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        if let front = NSWorkspace.shared.frontmostApplication, front.bundleIdentifier == ClaudeProfile.bundleIdentifier {
            search.claudeCameToFront(front)
            hotKey.turnOn()
        }
        search.refresh()
    }

    // Opening the app again shows the search.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        search.show()
        return false
    }

    @objc private func frontAppChanged(_ notification: Notification) {
        guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              app != .current else { return }
        if app.bundleIdentifier == ClaudeProfile.bundleIdentifier {
            search.claudeCameToFront(app)
            hotKey.turnOn()
            search.refresh()
        } else {
            hotKey.turnOff() // Command-S belongs to every other app
            search.close()
        }
    }

    private func addMenuBarItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let image = NSImage(systemSymbolName: "folder", accessibilityDescription: "Claude Folder Search")
        image?.isTemplate = true
        item.button?.image = image
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        let open = NSMenuItem(title: "Search Folders", action: #selector(openSearch), keyEquivalent: "")
        open.target = self
        menu.addItem(open)
        shortcutLine.isEnabled = false
        menu.addItem(shortcutLine)
        menu.addItem(.separator())
        topChatSwitch.target = self
        menu.addItem(topChatSwitch)
        pointerSwitch.target = self
        menu.addItem(pointerSwitch)
        loginSwitch.target = self
        menu.addItem(loginSwitch)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Claude Folder Search", action: #selector(NSApplication.terminate(_:)), keyEquivalent: ""))
        item.menu = menu
        statusItem = item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        topChatSwitch.state = search.model.opensTopChat ? .on : .off
        pointerSwitch.state = search.opensAtPointer ? .on : .off
        loginSwitch.state = LoginItem.isOn ? .on : .off
        shortcutLine.title = hotKey.isTaken ? "Command-S is used by another app" : "In Claude: Command-S"
    }

    @objc private func switchTopChat() {
        search.model.opensTopChat.toggle()
        UserDefaults.standard.set(search.model.opensTopChat, forKey: Self.opensTopChatKey)
    }

    @objc private func switchPointer() {
        search.opensAtPointer.toggle()
        UserDefaults.standard.set(search.opensAtPointer, forKey: Self.opensAtPointerKey)
    }

    @objc private func switchLogin() {
        do { try LoginItem.set(!LoginItem.isOn) } catch { log.error("could not change starting at login: \(error.localizedDescription, privacy: .public)") }
        if SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }

    @objc private func openSearch() { search.show() }

    // Without this, copy and paste would not work in the text box.
    private static func editMenu() -> NSMenu {
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let main = NSMenu()
        let item = NSMenuItem()
        item.submenu = edit
        main.addItem(item)
        return main
    }
}
