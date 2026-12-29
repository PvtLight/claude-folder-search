import AppKit
import OSLog
import SwiftUI

let log = Logger(subsystem: AppDelegate.bundleIdentifier, category: "app")

// Takes the keyboard without pulling Claude out of the front.
final class SearchPanel: NSPanel {
    var onReturn: () -> Void = {}
    override var canBecomeKey: Bool { true }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command {
            switch event.charactersIgnoringModifiers {
            case "s", "w": orderOut(nil); return true
            case "\r": onReturn(); return true
            default: break
            }
        }
        return super.performKeyEquivalent(with: event)
    }
}

final class SearchController: NSObject, NSWindowDelegate {
    let model = SearchModel()
    let field = NSTextField()
    let panel: SearchPanel
    var opensAtPointer = true // off: in the middle of Claude's window
    private let loading = DispatchQueue(label: "local.kai.foldersearch.loading", qos: .userInitiated)
    private var stores: [URL: ChatStore] = [:] // used on `loading` only
    private var isLoading = false
    private var shouldLoadAgain = false
    private weak var lastClaude: NSRunningApplication?

    override init() {
        panel = SearchPanel(contentRect: NSRect(origin: .zero, size: SearchView.size),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        super.init()
        panel.contentView = NSHostingView(rootView: SearchView(model: model, field: field))
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.delegate = self
        panel.onReturn = { [weak self] in self?.model.choose() }
        model.close = { [weak self] in self?.close() }
        model.open = { [weak self] chat in self?.open(chat) }
    }

    func toggle() { if panel.isVisible { close() } else { show() } }

    func show() {
        model.now = Date()
        model.mouseAtRest = NSEvent.mouseLocation
        model.state.startOver()
        panel.setFrame(frame(over: claude()), display: true)
        NSApp.unhideWithoutActivation()
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(field)
        log.notice("window up, has the keyboard: \(self.panel.isKeyWindow)")
        refresh()
    }

    func close() {
        guard panel.isVisible else { return }
        panel.orderOut(nil)
        if NSApp.isActive, let claude = claude() { claude.activate(from: .current, options: []) }
    }

    func windowDidResignKey(_ notification: Notification) { close() }

    // Claude's own link for a chat: the running app shows that chat.
    static func link(to chat: Chat) -> URL? { URL(string: "claude://claude.ai/epitaxy/\(chat.id)") }

    private func open(_ chat: Chat) {
        close()
        guard let link = Self.link(to: chat), let app = claude()?.bundleURL else { return }
        NSWorkspace.shared.open([link], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration()) { _, error in
            if let error { log.error("could not open a chat: \(error.localizedDescription, privacy: .public)") } else { log.notice("asked Claude to show a chat") }
        }
    }

    // MARK: Loading

    func refresh() {
        guard !isLoading else { shouldLoadAgain = true; return }
        guard let claude = claude() else {
            model.status = .problem("Claude isn’t open.")
            return
        }
        isLoading = true
        let process = claude.processIdentifier
        loading.async { [weak self] in
            guard let self else { return }
            let started = Date()
            let loaded = Result { try self.load(for: process) }
            DispatchQueue.main.async {
                self.finish(loaded, seconds: Date().timeIntervalSince(started))
            }
        }
    }

    private func load(for process: pid_t) throws -> (folders: [Folder], theme: String?, filesRead: Int) {
        let profile = try ClaudeProfile.current(processIdentifier: process)
        let store = stores[profile.chatsDirectory] ?? ChatStore()
        stores[profile.chatsDirectory] = store
        return (try store.folders(in: profile.chatsDirectory), profile.theme, store.filesReadLastTime)
    }

    private func finish(_ loaded: Result<(folders: [Folder], theme: String?, filesRead: Int), Error>, seconds: Double) {
        isLoading = false
        switch loaded {
        case .success(let new):
            panel.appearance = switch new.theme {
            case "dark": NSAppearance(named: .darkAqua)
            case "light": NSAppearance(named: .aqua)
            default: nil
            }
            if new.folders != model.state.folders { model.state.load(new.folders) }
            model.status = new.folders.isEmpty && new.filesRead > 0 ? .problem(Self.unreadable) : .ready
            log.notice("\(new.folders.count) folders, \(new.filesRead) files read in \(seconds, format: .fixed(precision: 2)) s")
        case .failure(let error):
            model.status = .problem(Self.unreadable)
            log.error("could not read the chats: \(String(describing: error), privacy: .public)")
        }
        if shouldLoadAgain { shouldLoadAgain = false; refresh() }
    }

    static let unreadable = "Can’t read Claude’s list of chats.\nA Claude update may have moved it, so this app needs a fix."

    // MARK: Where Claude is

    func claudeCameToFront(_ app: NSRunningApplication) { lastClaude = app }

    private func claude() -> NSRunningApplication? {
        if let front = NSWorkspace.shared.frontmostApplication, front.bundleIdentifier == ClaudeProfile.bundleIdentifier { return front }
        if let lastClaude, !lastClaude.isTerminated { return lastClaude }
        return NSRunningApplication.runningApplications(withBundleIdentifier: ClaudeProfile.bundleIdentifier).first
    }

    private func frame(over claude: NSRunningApplication?) -> NSRect {
        let size = SearchView.size
        let pointer = NSEvent.mouseLocation
        if opensAtPointer, let screen = NSScreen.screens.first(where: { NSMouseInRect(pointer, $0.frame, false) }) {
            return Self.place(size, at: pointer, on: screen.visibleFrame)
        }
        let window = claude.flatMap { Self.windowFrame(of: $0.processIdentifier) }
        let screen = window.flatMap { window in
            NSScreen.screens.max { $0.frame.intersection(window).size.area < $1.frame.intersection(window).size.area }
        } ?? NSScreen.main ?? NSScreen.screens[0]
        return Self.place(size, over: window ?? screen.visibleFrame, on: screen.visibleFrame)
    }

    // The pointer lands on the search bar, just above the first folder. Near an edge the window moves in to fit.
    static func place(_ size: CGSize, at pointer: NSPoint, on screen: NSRect) -> NSRect {
        fit(size, x: pointer.x - 140, y: pointer.y + 29 - size.height, on: screen)
    }

    // Centered in the app, about an inch above the box where you type, and always fully on the screen.
    // macOS doesn't tell where that box is, so its height is a typical one.
    static func place(_ size: CGSize, over window: NSRect, on screen: NSRect) -> NSRect {
        let textBox: CGFloat = 120, inch: CGFloat = 100
        let gap = min(textBox + inch, max(0, window.height - size.height))
        return fit(size, x: window.midX - size.width / 2, y: window.minY + gap, on: screen)
    }

    private static func fit(_ size: CGSize, x: CGFloat, y: CGFloat, on screen: NSRect) -> NSRect {
        let x = min(max(x, screen.minX), screen.maxX - size.width)
        let y = min(max(y, screen.minY), screen.maxY - size.height)
        return NSRect(x: x.rounded(), y: y.rounded(), width: size.width, height: size.height)
    }

    // The frontmost real window of an app, in screen coordinates that start at the bottom left.
    private static func windowFrame(of process: pid_t) -> NSRect? {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let windows = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]],
              let primary = NSScreen.screens.first else { return nil }
        for window in windows where (window[kCGWindowOwnerPID as String] as? pid_t) == process
            && (window[kCGWindowLayer as String] as? Int) == 0 {
            guard let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds), rect.width > 300, rect.height > 200 else { continue }
            return NSRect(x: rect.minX, y: primary.frame.maxY - rect.maxY, width: rect.width, height: rect.height)
        }
        return nil
    }
}

private extension CGSize {
    var area: CGFloat { width * height }
}
