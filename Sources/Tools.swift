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
                        ["id": $0.id, "title": $0.title, "new": $0.hasNews, "scheduled": $0.scheduled, "last": $0.lastActivity] as [String: Any]
                    }] as [String: Any]
                },
            ]
            print(String(decoding: try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]), as: UTF8.self))
            return 0
        } catch { print("Could not read the chats: \(error)"); return 1 }
    }

    // Made-up chats, so the pictures can be shown to anyone.
    private static func sampleFolders() -> [Folder] {
        let now = Date().timeIntervalSince1970 * 1000
        let samples: [(String, [(title: String, minutes: Double, isNew: Bool, isPinned: Bool)])] = [
            ("webshop", [("Fix the checkout button on phones", 2, true, false), ("Speed up the product page", 14, false, false),
                         ("Black Friday launch plan", 55, true, true), ("Add gift cards", 190, false, false), ("Why did signups drop on Tuesday?", 420, false, false),
                         ("Move images to the new storage", 1500, false, false), ("Write tests for refunds", 2900, false, false), ("Shipping prices for Canada", 4400, false, false)]),
            ("webshop-api", [("Rate limits for the public API", 8, true, false), ("Clean up old webhooks", 75, false, false), ("Upgrade the database", 1600, false, false)]),
            ("webshop-docs", [("Rewrite the getting started guide", 240, false, false), ("Check for broken links", 3100, false, false)]),
            ("mobile-app", [("Dark mode for settings", 21, true, false), ("Crash when opening a photo", 130, false, false), ("Release notes for 2.4", 1700, false, false)]),
            ("garden-planner", [("Watering reminders", 65, false, false), ("Import the plant list", 1900, false, false)]),
            ("budget-tracker", [("Monthly report by category", 95, true, false), ("Read bank CSV files", 2100, false, false)]),
            ("photo-sorter", [("Find duplicate photos", 300, false, false)]),
            ("home-server", [("Nightly backups", 700, false, false), ("Update everything safely", 5200, false, false)]),
            ("recipe-site", [("Print view for recipes", 1300, false, false)]),
            ("portfolio", [("New landing page", 2600, false, false)]),
            ("band-website", [("Tour dates page", 4000, false, false)]),
        ]
        return FolderList.build(from: samples.enumerated().flatMap { index, sample in
            sample.1.map { chat in
                Chat(id: sample.0 + chat.title, title: chat.title, folderPath: "/Users/sam/" + sample.0, lastActivity: now - chat.minutes * 60_000,
                     lastOpened: now - Double(index) * 60_000, hasNews: chat.isNew, pinned: chat.isPinned, scheduled: false)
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
            for dark in [false, true] {
                let look = dark ? "-dark" : "-light"
                try picture("search" + look, dark: dark) { $0.state.type("web") }
                try picture("chats" + look, dark: dark) { $0.state.type("webshop"); $0.state.enterFolder(); $0.state.move(2) }
            }
            return 0
        } catch { print("Could not make the pictures: \(error)"); return 1 }
    }
}
