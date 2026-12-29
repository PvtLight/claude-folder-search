import AppKit
import Carbon

// Runs on made-up chats in a temporary folder and never shows a window.
enum SelfTest {
    private static var checks = 0
    private static var failures = 0

    private static func check(_ passed: Bool, _ what: String) {
        checks += 1
        if !passed { failures += 1; print("FAILED: \(what)") }
    }

    private static func equal<T: Equatable>(_ got: T, _ wanted: T, _ what: String) {
        check(got == wanted, "\(what): got \(got), wanted \(wanted)")
    }

    static func run() -> Int32 {
        do {
            reading()
            grouping()
            matching()
            try storing()
            highlighting()
            try finding()
            placing()
            pressing()
            ages()
            typing()
        } catch { check(false, "threw \(error)") }
        print(failures == 0 ? "All \(checks) checks passed" : "\(failures) of \(checks) checks failed")
        return failures == 0 ? 0 : 1
    }

    // MARK: Made-up chats

    private static func chat(_ id: String, _ folder: String, title: String = "Chat", active: Double = 0, opened: Double = 0,
                             pinned: Bool = false, scheduled: Bool = false) -> Chat {
        Chat(id: id, title: title, folderPath: folder, lastActivity: active, lastOpened: opened, hasNews: false, pinned: pinned, scheduled: scheduled)
    }

    private static func parse(_ record: [String: Any]) -> ChatFile.Outcome {
        ChatFile.parse((try? JSONSerialization.data(withJSONObject: record)) ?? Data())
    }

    private static func parsed(_ record: [String: Any]) -> Chat? {
        if case .chat(let chat) = parse(record) { return chat }
        return nil
    }

    // Made-up folder names. The first one is the folder opened last.
    private static let names = ["shopkeeper-apps", "crm", "acme-sharedauth", "ShopMiddleman", "Orbit", "PhotoGifs", "AllMyLogAnalysis",
        "betterpagelink", "delete-my-files", "ShopLanding", "sunz", "bloom", "Sam Prompts", "patch", "infra-agent", "quicklinks-nextjs",
        "Robbie", "quicksearch", "castle", "input-guard", "Newsletter-Emails", "SamEllery", "history-guard", "lap6discussion",
        "talk-to-us", "all-mobile-apps", "tractor-index", "garden-wiki"]

    private static let folders = FolderList.build(from: names.enumerated().flatMap { index, name in
        (0..<3).map { chat("\(name)-\($0)", "/Users/sam/Documents/\(name)", title: "\(name) chat \($0)",
                           active: Double(1000 - index * 10 - $0), opened: Double(1000 - index)) }
    })

    // MARK: Checks

    private static func reading() {
        let base: [String: Any] = ["sessionId": "local_1", "title": " Fix login ", "originCwd": "/a/crm", "cwd": "/a/crm",
                                   "createdAt": 5, "lastActivityAt": 100, "lastFocusedAt": 50, "lastTurnEdgeAt": 90]
        equal(parsed(base)?.title, "Fix login", "title is trimmed")
        equal(parsed(base)?.lastActivity, 100, "last activity")
        equal(parsed(base)?.hasNews, true, "finished after it was opened")
        equal(parsed(base.merging(["lastFocusedAt": 95]) { $1 })?.hasNews, false, "opened after it finished")
        equal(parsed(base.merging(["turnOpenAt": 91]) { $1 })?.hasNews, false, "still working")
        equal(parsed(base.merging(["title": ""]) { $1 })?.title, "Untitled chat", "empty title")
        equal(parsed(base.merging(["isStarred": true, "scheduledTaskId": "t"]) { $1 })?.pinned, true, "pinned")
        equal(parsed(base.merging(["scheduledTaskId": "t"]) { $1 })?.scheduled, true, "scheduled")
        equal(parse(base.merging(["isArchived": true]) { $1 }), .skip, "archived chats are left out")
        equal(parse(base.merging(["spawnedFrom": ["btw": true]]) { $1 }), .skip, "side chats are left out")
        check(parsed(base.merging(["spawnedFrom": ["btw": true, "detached": true]]) { $1 }) != nil, "a detached side chat is a chat")
        check(parsed(base.merging(["spawnedFrom": ["userFork": true]]) { $1 }) != nil, "a fork is a chat")
        equal(ChatFile.parse(Data("{\"sessionId\": \"loc".utf8)), .unreadable, "half-written file")
        equal(ChatFile.folderPath(origin: "/a/crm/", current: "/a/crm/.claude/worktrees/x"), "/a/crm", "origin wins, slash dropped")
        equal(ChatFile.folderPath(origin: nil, current: "/a/crm/.claude/worktrees/x"), "/a/crm", "worktree belongs to its folder")
        equal(ChatFile.folderPath(origin: "/x/scratch-workspaces/1/2/scratch-3", current: nil), "", "scratch chats have no folder")
        equal(ChatFile.folderPath(origin: nil, current: nil), "", "no folder at all")
    }

    private static func grouping() {
        let built = FolderList.build(from: [
            chat("a", "/d/crm", active: 1, opened: 5), chat("b", "/d/crm", active: 9, opened: 1), chat("c", "/d/crm", active: 99, scheduled: true),
            chat("d", "/d/sunz", active: 50, opened: 20), chat("e", "", active: 2), chat("f", "/x/api", opened: 3), chat("g", "/y/api", opened: 2),
        ])
        equal(built.map(\.name), ["sunz", "crm", "api (x)", "api (y)", "No folder"], "opened last comes first, same names are told apart")
        equal(built[1].chats.map(\.id), ["b", "a", "c"], "newest first, scheduled runs last")
        equal(built[1].count, 2, "scheduled runs are not counted")
        equal(FolderList.build(from: []), [], "no chats")

        let pins = FolderList.build(from: [
            chat("watch", "/d/crm", title: "Night watch", active: 99, opened: 50, pinned: true), chat("old", "/d/crm", title: "Old fix", active: 1),
            chat("new", "/d/crm", title: "New fix", active: 5), chat("plan", "/d/crm", title: "Plan", active: 70, pinned: true),
            chat("run", "/d/crm", active: 80, pinned: true, scheduled: true), chat("only", "/d/sunz", active: 3, opened: 9, pinned: true),
        ])
        equal(pins[0].chats.map(\.id), ["new", "old", "watch", "plan", "run"], "pinned chats come after the others, scheduled runs last")
        equal(pins[0].count, 4, "pinned chats are counted")
        equal(pins.map(\.name), ["crm", "sunz"], "a folder last used through a pinned chat is still on top")
        var opened: [String] = []
        let model = SearchModel()
        model.open = { opened.append($0.id) }
        model.state.load(pins)
        model.chooseFolder("/d/crm")
        equal(opened, ["new"], "a folder never opens its pinned chat, even the newest and last used one")
        model.chooseFolder("/d/sunz")
        equal(opened.last, "only", "unless it has no other")
        model.state.enterFolder("/d/crm")
        equal(model.state.chosenChat?.id, "new", "inside the folder the highlight starts on a chat that isn't pinned")
        model.state.type("watch")
        equal(model.state.chosenChat?.id, "watch", "a pinned chat is still found by its title")
    }

    private static func matching() {
        func first(_ query: String) -> String? { Match.folders(folders, for: query).rows.first?.folder.name }
        func all(_ query: String) -> [String] { Match.folders(folders, for: query).rows.map(\.folder.name) }
        equal(all(""), names, "nothing typed: every folder, opened last first")
        equal(all("shop"), ["shopkeeper-apps", "ShopMiddleman", "ShopLanding"], "a few letters")
        let expected = [
            "crm": "crm", "CRM.": "crm", "acme crm": "crm", "acme": "acme-sharedauth", "acme shared auth": "acme-sharedauth",
            "Shop Middleman": "ShopMiddleman", "middle": "ShopMiddleman", "shop keeper": "shopkeeper-apps", "ShopKeeper": "shopkeeper-apps",
            "landing": "ShopLanding", "dmf": "delete-my-files", "delete my files": "delete-my-files", "files": "delete-my-files",
            "log": "AllMyLogAnalysis", "all my log": "AllMyLogAnalysis", "sunz": "sunz", "better page link": "betterpagelink",
            "sam": "Sam Prompts", "sam e": "SamEllery", "news": "Newsletter-Emails", "lap": "lap6discussion", "6": "lap6discussion",
            "quick links": "quicklinks-nextjs", "quicksearch": "quicksearch", "prompts": "Sam Prompts", "guard": "input-guard",
            "orbit": "Orbit", "shop apps": "shopkeeper-apps", "shopkeeper web": "shopkeeper-apps", "lap 6": "lap6discussion", "photo": "PhotoGifs", "gifs": "PhotoGifs", "shopkeper": "shopkeeper-apps", "infra": "infra-agent",
        ]
        for (query, name) in expected.sorted(by: { $0.key < $1.key }) { equal(first(query), name, "typing “\(query)”") }
        check(!all("crm").contains("Robbie"), "folders that don't match are gone")

        let about = Match.folders(FolderList.build(from: [
            chat("a", "/d/crm", title: "Fix the Sign-up page"), chat("b", "/d/crm", title: "Costs"), chat("c", "/d/sunz", title: "Résumé"),
        ]), for: "sign-up fix")
        equal(about.byChatTitle, true, "no such folder: look at chat titles")
        equal(about.rows.map(\.folder.name), ["crm"], "folder with a chat about it")
        equal(about.rows.first?.chats.map(\.id), ["a"], "only the chats about it")
        equal(all("zzqx"), [], "no match at all")
        let product = Match.folders(FolderList.build(from: [
            chat("a", "/d/sunz", title: "Payments", opened: 9), chat("b", "/d/patch", title: "Sun auto notes", opened: 8),
            chat("c", "/d/ShopMiddleman", title: "Sun Auto night 23", opened: 1), chat("d", "/d/ShopMiddleman", title: "Sun Auto bug", opened: 1),
        ]), for: "sun auto")
        equal(product.rows.map(\.folder.name), ["ShopMiddleman", "patch"], "a product name finds the folder with the most chats about it")
        equal(product.rows.map(\.count), [2, 1], "and shows how many")
        equal(all(" - "), names, "only punctuation counts as nothing typed")
        equal(Match.words("AllMyLogAnalysis2 lap6-HTMLPage"), ["all", "my", "log", "analysis", "2", "lap", "6", "html", "page"], "words")
        equal(Match.chats([chat("c", "", title: "Résumé")], for: "resume").count, 1, "accents don't matter")
    }

    private static func storing() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("folder-search-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        func write(_ id: String, _ text: String, at second: Double) throws {
            let url = directory.appendingPathComponent("local_\(id).json")
            try Data(text.utf8).write(to: url)
            try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: second)], ofItemAtPath: url.path)
        }
        func record(_ id: String, _ title: String, archived: Bool = false) -> String {
            "{\"sessionId\":\"local_\(id)\",\"title\":\"\(title)\",\"originCwd\":\"/d/crm\",\"isArchived\":\(archived)}"
        }
        let store = ChatStore()
        func titles() throws -> [String] { try store.folders(in: directory).flatMap(\.chats).map(\.title).sorted() }

        try write("1", record("1", "One"), at: 1)
        try write("2", record("2", "Two"), at: 1)
        try write("3", record("3", "Old", archived: true), at: 1)
        try Data("{}".utf8).write(to: directory.appendingPathComponent("scheduled-tasks.json"))
        equal(try titles(), ["One", "Two"], "reads the open chats")
        equal(store.filesReadLastTime, 3, "first load reads every chat")
        equal(try titles(), ["One", "Two"], "same again")
        equal(store.filesReadLastTime, 0, "nothing changed, nothing read")
        try write("1", record("1", "One, renamed"), at: 2)
        equal(try titles(), ["One, renamed", "Two"], "picks up a new title")
        equal(store.filesReadLastTime, 1, "reads only what changed")
        try write("1", "{\"sessionId\":", at: 3)
        equal(try titles(), ["One, renamed", "Two"], "a half-written file keeps what was known")
        try write("1", record("1", "One, saved"), at: 3)
        equal(try titles(), ["One, saved", "Two"], "and is read again once it is whole")
        try write("3", record("3", "Back"), at: 4)
        equal(try titles(), ["Back", "One, saved", "Two"], "an unarchived chat comes back")
        try FileManager.default.removeItem(at: directory.appendingPathComponent("local_3.json"))
        try Data().write(to: directory.appendingPathComponent("deleted_2"))
        equal(try titles(), ["One, saved"], "deleted chats are gone")
        check((try? store.folders(in: directory.appendingPathComponent("missing"))) == nil, "a missing folder is an error, not an empty list")
    }

    private static func highlighting() {
        var state = SearchState()
        state.move(1); state.enterFolder()
        equal(state.isInsideFolder, false, "nothing to enter yet")
        state.load(folders)
        equal(state.row?.folder.name, "shopkeeper-apps", "starts on the folder opened last")
        equal(state.chats.count, 3, "and shows its chats")
        check(state.chosenChat == nil, "no chat is chosen while picking a folder")
        state.move(-1)
        equal(state.row?.folder.name, "shopkeeper-apps", "stops at the top")
        state.move(1000)
        equal(state.row?.folder.name, names.last, "stops at the bottom")
        state.type("shop")
        equal(state.row?.folder.name, "shopkeeper-apps", "typing goes back to the best match")
        state.move(1)
        state.enterFolder()
        equal(state.row?.folder.name, "ShopMiddleman", "into the highlighted folder")
        equal(state.query, "", "the text box is free again")
        equal(state.chosenChat?.id, "ShopMiddleman-0", "on its newest chat")
        state.move(1)
        equal(state.chosenChat?.id, "ShopMiddleman-1", "down one chat")
        state.type("chat 2")
        equal(state.chats.map(\.id), ["ShopMiddleman-2"], "typing narrows its chats")
        equal(state.chosenChat?.id, "ShopMiddleman-2", "and highlights the first of them")
        state.type("nope")
        check(state.chosenChat == nil, "nothing to open when no chat matches")
        state.load(folders)
        equal(state.query, "nope", "fresh data leaves the text alone")
        state.leaveFolder()
        equal(state.query, "shop", "back to what was typed")
        equal(state.row?.folder.name, "ShopMiddleman", "and to the same folder")
        state.enterFolder("/Users/sam/Documents/ShopLanding")
        equal(state.chosenChat?.id, "ShopLanding-0", "clicking a folder enters it")
        state.enterFolder("/Users/sam/Documents/shopkeeper-apps")
        equal(state.chosenChat?.id, "shopkeeper-apps-0", "clicking another one moves there")
        state.load(folders.filter { $0.name != "shopkeeper-apps" })
        equal(state.isInsideFolder, false, "a folder that vanished lets go")
        equal(state.row?.folder.name, "ShopMiddleman", "and the next match is highlighted")
        state.startOver()
        equal(state.query, "", "starting over clears the text")
        state.load(Array(folders.reversed()))
        equal(state.row?.folder.name, names.last, "an untouched highlight follows the top of the list")
        state.move(1)
        let kept = state.row?.folder.name
        state.load(folders)
        equal(state.row?.folder.name, kept, "a moved highlight stays on its folder")
    }

    private static func finding() throws {
        equal(ClaudeProfile.arguments(of: getpid()), CommandLine.arguments, "reads how an app was started")
        equal(ClaudeProfile.arguments(of: -1), [], "no such app")
        equal(SearchController.link(to: chat("local_0a1b", ""))?.absoluteString, "claude://claude.ai/epitaxy/local_0a1b", "the chat's link")
    }

    private static func placing() {
        let screen = NSRect(x: 0, y: 0, width: 1500, height: 940), size = CGSize(width: 800, height: 500)
        equal(SearchController.place(size, over: screen, on: screen), NSRect(x: 350, y: 220, width: 800, height: 500), "centered, an inch above the text box")
        let corner = SearchController.place(size, over: NSRect(x: 1300, y: -200, width: 600, height: 400), on: screen)
        check(screen.contains(corner), "always fully on the screen")
        let left = NSRect(x: -5120, y: 200, width: 5120, height: 1440)
        check(left.contains(SearchController.place(size, over: NSRect(x: -3000, y: 300, width: 1800, height: 1200), on: left)), "on a second display")

        equal(SearchController.place(size, at: NSPoint(x: 400, y: 800), on: screen), NSRect(x: 260, y: 329, width: 800, height: 500), "the pointer lands on the search bar")
        for (display, name) in [(screen, "main display"), (left, "second display")] {
            for x in [display.minX, display.midX, display.maxX] {
                for y in [display.minY, display.midY, display.maxY] {
                    check(display.contains(SearchController.place(size, at: NSPoint(x: x, y: y), on: display)), "fully visible with the pointer at \(x), \(y) on the \(name)")
                }
            }
        }
    }

    // An unlikely shortcut, so a real one is never taken away while this runs.
    private static func pressing() {
        var pressed = 0
        let key = HotKey(keyCode: kVK_F19, modifiers: controlKey | optionKey | shiftKey | cmdKey) { pressed += 1 }
        equal(key.isOn, false, "a shortcut starts off")
        key.turnOn(); key.turnOn()
        equal(key.isOn, true, "macOS accepts the shortcut")
        func send(_ signature: OSType) {
            var event: EventRef?
            var identifier = EventHotKeyID(signature: signature, id: 1)
            CreateEvent(nil, OSType(kEventClassKeyboard), UInt32(kEventHotKeyPressed), 0, 0, &event)
            SetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), MemoryLayout<EventHotKeyID>.size, &identifier)
            SendEventToEventTarget(event, GetApplicationEventTarget())
            RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        }
        send(0x4653_5243)
        equal(pressed, 1, "one press, one action")
        send(0x1234_5678)
        equal(pressed, 1, "someone else's shortcut is ignored")
        key.turnOff()
        equal(key.isOn, false, "and it can be switched off")
        key.turnOn()
        equal(key.isOn, true, "and on again")
        key.turnOff()
    }

    private static func ages() {
        let now = Date(timeIntervalSince1970: 10_000_000)
        func age(_ seconds: Double) -> String { Age.text(since: (10_000_000 - seconds) * 1000, now: now) }
        equal([age(-5), age(30), age(300), age(7200), age(3 * 86400), age(20 * 86400)], ["now", "now", "5m", "2h", "3d", "2w"], "ages")
    }

    // The real text box and its keys, in a window that stays hidden.
    private static func typing() {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let search = SearchController()
        var opened: [String] = []
        var closed = 0
        search.model.open = { opened.append($0.id) }
        search.model.close = { closed += 1 }
        search.model.status = .ready
        search.model.opensTopChat = false
        search.model.state.load(folders)
        func settle() { search.panel.contentView?.layoutSubtreeIfNeeded(); RunLoop.main.run(until: Date().addingTimeInterval(0.03)) }
        settle()
        check(search.panel.makeFirstResponder(search.field), "the text box takes the keyboard")
        guard let editor = search.field.currentEditor() as? NSTextView else { return check(false, "the text box can be typed in") }
        func press(_ command: Selector) { editor.doCommand(by: command); settle() }

        editor.insertText("shop", replacementRange: editor.selectedRange()); settle()
        equal(search.model.state.results.rows.count, 3, "typing filters the folders")
        press(#selector(NSResponder.moveDown(_:)))
        equal(search.model.state.row?.folder.name, "ShopMiddleman", "down arrow")
        press(#selector(NSResponder.insertNewline(_:)))
        equal(search.model.state.isInsideFolder, true, "Return goes into the folder")
        equal(search.field.stringValue, "", "and clears the text box")
        equal(opened, [], "without opening a chat yet")
        press(#selector(NSResponder.moveDown(_:)))
        press(#selector(NSResponder.insertNewline(_:)))
        equal(opened, ["ShopMiddleman-1"], "Return again opens the highlighted chat")
        press(#selector(NSResponder.deleteBackward(_:)))
        equal(search.field.stringValue, "shop", "Delete on an empty box goes back to the folders")
        press(#selector(NSResponder.moveLeft(_:)))
        equal(search.model.state.isInsideFolder, false, "left arrow only moves the cursor there")
        press(#selector(NSResponder.moveRight(_:)))
        equal(search.model.state.isInsideFolder, false, "right arrow inside the text only moves the cursor")
        press(#selector(NSResponder.moveRight(_:)))
        equal(search.model.state.isInsideFolder, true, "right arrow at the end goes into the folder")
        press(#selector(NSResponder.insertBacktab(_:)))
        equal(search.model.state.isInsideFolder, false, "Shift-Tab goes back")
        press(#selector(NSResponder.insertTab(_:)))
        equal(search.model.state.isInsideFolder, true, "Tab goes in")
        editor.insertText("zzz", replacementRange: editor.selectedRange()); settle()
        press(#selector(NSResponder.insertNewline(_:)))
        equal(opened.count, 1, "Return with no chat left does nothing")
        press(#selector(NSResponder.cancelOperation(_:)))
        equal(closed, 1, "Esc closes")

        search.model.opensTopChat = true
        search.model.state.startOver(); opened = []; settle()
        press(#selector(NSResponder.moveDown(_:)))
        press(#selector(NSResponder.insertNewline(_:)))
        equal(opened, ["\(names[1])-0"], "switch on: Return on a folder opens its top chat")
        search.model.chooseFolder("/Users/sam/Documents/Orbit")
        equal(opened.last, "Orbit-0", "and so does a click")
        press(#selector(NSResponder.moveRight(_:)))
        equal(search.model.state.isInsideFolder, true, "the right arrow still goes to its chats")
        search.model.state.startOver()
        search.model.mouseAtRest = NSEvent.mouseLocation
        search.model.pointAt("/Users/sam/Documents/Orbit")
        equal(search.model.state.row?.folder.name, names[0], "a still mouse changes nothing")
        search.model.mouseAtRest = NSPoint(x: -99_999, y: 0)
        search.model.pointAt("/Users/sam/Documents/Orbit")
        equal(search.model.state.row?.folder.name, "Orbit", "a mouse resting on a folder shows its chats")
        equal(opened.count, 2, "without opening one")
        check(!search.panel.isVisible, "nothing was shown on screen")
    }
}
