import AppKit

// For checking the app from the command line. Neither one shows anything on screen or changes a file of Claude's.
enum Tools {
    private static func load() throws -> (store: ChatStore, directory: URL) {
        let claude = NSRunningApplication.runningApplications(withBundleIdentifier: ClaudeProfile.bundleIdentifier).first
        return (ChatStore(), try ClaudeProfile.current(processIdentifier: claude?.processIdentifier).chatsDirectory)
    }

    static func list(query: String) -> Int32 {
        do {
            let (store, directory) = try load()
            let clock = ContinuousClock()
            var folders: [Folder] = []
            let first = try clock.measure { folders = try store.folders(in: directory) }
            let filesRead = store.filesReadLastTime
            let again = try clock.measure { folders = try store.folders(in: directory) }
            var results = Match.Results(rows: [], byChatTitle: false)
            let filter = clock.measure { results = Match.folders(folders, for: query) }
            let report: [String: Any] = [
                "firstLoad": "\(first), \(filesRead) files", "refresh": "\(again), \(store.filesReadLastTime) files", "filter": "\(filter)",
                "byChatTitle": results.byChatTitle,
                "folders": results.rows.map { row in
                    ["name": row.folder.name, "path": row.folder.path, "count": row.folder.count, "chats": row.chats.map {
                        ["id": $0.id, "title": $0.title, "new": $0.hasNews, "pinned": $0.pinned, "scheduled": $0.scheduled, "last": $0.lastActivity] as [String: Any]
                    }] as [String: Any]
                },
            ]
            print(String(decoding: try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]), as: UTF8.self))
            return 0
        } catch { print("Could not read the chats: \(error)"); return 1 }
    }

    // Made-up folders and chats, so the pictures can be shown to anyone. A lot of them: that is who this app is for.
    private static func sampleFolders() -> [Folder] {
        let now = Date().timeIntervalSince1970 * 1000
        let counts: KeyValuePairs = [
            "webshop": 64, "mobile-app": 47, "webshop-api": 33, "analytics": 21, "client-portal": 38, "budget-tracker": 12, "webshop-admin": 26,
            "email-templates": 9, "home-server": 14, "design-system": 29, "photo-sorter": 7, "booking-site": 31, "webshop-docs": 11, "data-pipeline": 18,
            "garden-planner": 6, "chat-widget": 23, "band-website": 5, "internal-tools": 42, "recipe-site": 8, "landing-pages": 19, "billing": 27,
            "browser-extension": 13, "portfolio": 4, "support-bot": 22, "game-prototype": 10, "infrastructure": 35, "newsletter": 7, "course-notes": 3,
            "inventory": 16, "job-board": 12, "playground": 9, "old-website": 5,
        ]
        let titles = [
            "Fix the checkout button on phones", "Speed up the product page", "Black Friday launch plan", "Watch the new release", "Add gift cards",
            "Why did signups drop on Tuesday?", "Move images to the new storage", "Write tests for refunds", "Shipping prices for Canada",
            "Clean up old discount codes", "Search shows sold out items", "Upgrade the database", "Dark mode for settings", "Nightly backups",
            "Emails land in spam", "Check for broken links", "Rewrite the getting started guide", "Rate limits for the public API",
        ]
        let new: Set = [0, 3, 4, 8, 11]
        return FolderList.build(from: counts.enumerated().flatMap { index, folder in
            (0..<folder.value).map { number in
                let title = titles[(number + index * 5) % titles.count]
                let minutes = Double(index * 9 + 2) + pow(Double(number), 2) * 13
                return Chat(id: "\(folder.key) \(number)", title: title, folderPath: "/Users/sam/" + folder.key, lastActivity: now - minutes * 60_000,
                            lastOpened: now - Double(index + number * 100) * 60_000, hasNews: new.contains(number), pinned: index == 0 && number == 2, scheduled: false)
            }
        })
    }

    static func pictures(into directory: URL) -> Int32 {
        NSApplication.shared.setActivationPolicy(.prohibited)
        do {
            let folders = sampleFolders()
            func picture(_ name: String, dark: Bool = false, _ prepare: (SearchModel) -> Void) throws {
                let search = SearchController()
                search.panel.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                search.model.status = .ready
                search.model.state.load(folders)
                prepare(search.model)
                guard let view = search.panel.contentView else { return }
                for _ in 0..<6 { view.layoutSubtreeIfNeeded(); RunLoop.main.run(until: Date().addingTimeInterval(0.04)) }
                guard let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(view.bounds.width * 2), pixelsHigh: Int(view.bounds.height * 2),
                    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return }
                image.size = view.bounds.size
                view.cacheDisplay(in: view.bounds, to: image)
                try image.representation(using: .png, properties: [:])?.write(to: directory.appendingPathComponent(name + ".png"))
            }
            print("\(folders.count) folders, \(folders.reduce(0) { $0 + $1.count }) chats")
            for dark in [false, true] {
                let look = dark ? "-dark" : "-light"
                try picture("folders" + look, dark: dark) { _ in }
                try picture("search" + look, dark: dark) { $0.state.type("web") }
                try picture("chats" + look, dark: dark) { $0.state.type("webshop"); $0.state.enterFolder(); $0.state.move(2) }
            }
            return 0
        } catch { print("Could not make the pictures: \(error)"); return 1 }
    }
}
