import Darwin
import Foundation

// One open chat, as far as the search needs it.
struct Chat: Equatable, Identifiable {
    let id: String
    let title: String
    let folderPath: String // "" when the chat has no folder
    let lastActivity: Double // milliseconds since 1970
    let lastOpened: Double
    let hasNews: Bool // something finished since it was last opened
    let pinned: Bool
    let scheduled: Bool // a run of a scheduled task

    // Claude shows a pinned chat in its Pinned section, away from the folder. So it is never the folder's top chat
    // while there is another one.
    var place: Int { scheduled ? 2 : pinned ? 1 : 0 }
}

struct Folder: Equatable, Identifiable {
    let path: String
    let name: String
    let chats: [Chat] // newest first, then the pinned ones, then scheduled runs
    let count: Int // without scheduled runs
    let lastOpened: Double
    var id: String { path }
}

enum ChatFile {
    enum Outcome: Equatable { case chat(Chat), skip, unreadable }

    static func parse(_ data: Data) -> Outcome {
        guard let record = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let id = record["sessionId"] as? String else { return .unreadable }
        if record["isArchived"] as? Bool == true { return .skip }
        // Side chats (/btw) live inside another chat and are not in the sidebar.
        if let origin = record["spawnedFrom"] as? [String: Any],
           origin["btw"] as? Bool == true, origin["detached"] as? Bool != true { return .skip }

        func time(_ key: String) -> Double { (record[key] as? NSNumber)?.doubleValue ?? 0 }
        let title = (record["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let opened = time("lastFocusedAt")
        return .chat(Chat(
            id: id,
            title: title.isEmpty ? "Untitled chat" : title,
            folderPath: folderPath(origin: record["originCwd"] as? String, current: record["cwd"] as? String),
            lastActivity: max(time("lastActivityAt"), time("createdAt")),
            lastOpened: opened,
            hasNews: time("turnOpenAt") == 0 && time("lastTurnEdgeAt") > opened,
            pinned: record["isStarred"] as? Bool == true,
            scheduled: !((record["scheduledTaskId"] as? String) ?? "").isEmpty))
    }

    // Chats in a worktree belong to the folder the worktree was made from.
    static func folderPath(origin: String?, current: String?) -> String {
        var path = [origin, current].compactMap { $0 }.first { !$0.isEmpty } ?? ""
        if path.contains("/scratch-workspaces/") { return "" }
        if let worktree = path.range(of: "/.claude/worktrees/") { path = String(path[..<worktree.lowerBound]) }
        while path.count > 1, path.hasSuffix("/") { path.removeLast() }
        return path
    }
}

enum FolderList {
    static func build(from chats: [Chat]) -> [Folder] {
        let grouped = Dictionary(grouping: chats, by: \.folderPath)
        var sameName: [String: Int] = [:]
        for path in grouped.keys { sameName[baseName(path).lowercased(), default: 0] += 1 }
        return grouped.map { path, chats in
            var name = baseName(path)
            if sameName[name.lowercased(), default: 0] > 1 {
                name += " (" + ((path as NSString).deletingLastPathComponent as NSString).lastPathComponent + ")"
            }
            let sorted = chats.sorted {
                $0.place != $1.place ? $0.place < $1.place
                    : $0.lastActivity != $1.lastActivity ? $0.lastActivity > $1.lastActivity : $0.id < $1.id
            }
            return Folder(path: path, name: name, chats: sorted, count: sorted.filter { !$0.scheduled }.count,
                          lastOpened: sorted.map(\.lastOpened).max() ?? 0)
        }.sorted { $0.lastOpened != $1.lastOpened ? $0.lastOpened > $1.lastOpened : $0.name < $1.name }
    }

    private static func baseName(_ path: String) -> String {
        path.isEmpty ? "No folder" : (path as NSString).lastPathComponent
    }
}

// Keeps every chat file it has read and only rereads the ones that changed.
final class ChatStore {
    private struct Entry { let modified: Date; let size: Int; let chat: Chat? }
    private var entries: [String: Entry] = [:]
    private var directory: URL?
    private(set) var filesReadLastTime = 0

    func folders(in directory: URL) throws -> [Folder] {
        if directory != self.directory { entries = [:]; self.directory = directory }
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .fileSizeKey]
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys))

        var deleted: Set<String> = []
        var present: Set<String> = []
        var changed: [(name: String, url: URL, modified: Date, size: Int)] = []
        for url in files {
            let name = url.lastPathComponent
            if name.hasPrefix("deleted_") { deleted.insert("local_" + name.dropFirst("deleted_".count)); continue }
            guard name.hasPrefix("local_"), name.hasSuffix(".json") else { continue }
            present.insert(name)
            guard let values = try? url.resourceValues(forKeys: keys),
                  let modified = values.contentModificationDate, let size = values.fileSize else { continue }
            if let known = entries[name], known.modified == modified, known.size == size { continue }
            changed.append((name, url, modified, size))
        }

        var outcomes = [ChatFile.Outcome](repeating: .unreadable, count: changed.count)
        let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: changed.count) { index in
            let outcome = autoreleasepool {
                (try? Data(contentsOf: changed[index].url)).map(ChatFile.parse) ?? .unreadable
            }
            lock.lock(); outcomes[index] = outcome; lock.unlock()
        }
        for (file, outcome) in zip(changed, outcomes) {
            switch outcome {
            case .chat(let chat): entries[file.name] = Entry(modified: file.modified, size: file.size, chat: chat)
            case .skip: entries[file.name] = Entry(modified: file.modified, size: file.size, chat: nil)
            case .unreadable: break // caught mid-write: keep what was known and read it again next time
            }
        }
        for name in entries.keys where !present.contains(name) { entries[name] = nil }
        filesReadLastTime = changed.count
        return FolderList.build(from: entries.values.compactMap(\.chat).filter { !deleted.contains($0.id) })
    }
}

// Where the running Claude app keeps its chats, for the account it is signed in to.
struct ClaudeProfile: Equatable {
    static let bundleIdentifier = "com.anthropic.claudefordesktop"
    let chatsDirectory: URL
    let theme: String?

    enum Problem: Error { case noAccount }

    static func current(processIdentifier: pid_t?) throws -> ClaudeProfile {
        let flag = "--user-data-dir="
        let custom = processIdentifier.map(arguments(of:))?.last { $0.hasPrefix(flag) }.map { String($0.dropFirst(flag.count)) }
        let data = custom.map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Claude", isDirectory: true)
        let config = (try? Data(contentsOf: data.appendingPathComponent("config.json")))
            .flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any]
        guard let account = config?["lastKnownAccountUuid"] as? String, !account.isEmpty,
              let organization = config?["lastActiveOrgUuid"] as? String, !organization.isEmpty else { throw Problem.noAccount }
        return ClaudeProfile(
            chatsDirectory: data.appendingPathComponent("claude-code-sessions/\(account)/\(organization)", isDirectory: true),
            theme: config?["userThemeMode"] as? String)
    }

    static func arguments(of processIdentifier: pid_t) -> [String] {
        var name: [Int32] = [CTL_KERN, KERN_PROCARGS2, processIdentifier]
        var size = 0
        guard sysctl(&name, 3, nil, &size, nil, 0) == 0, size > 4 else { return [] }
        var bytes = [UInt8](repeating: 0, count: size)
        guard sysctl(&name, 3, &bytes, &size, nil, 0) == 0, size > 4 else { return [] }
        let expected = Int(bytes.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) })
        var index = 4 // the count, then the program's path, then padding, then the arguments
        while index < size, bytes[index] != 0 { index += 1 }
        while index < size, bytes[index] == 0 { index += 1 }
        var found: [String] = []
        var start = index
        while index < size, found.count < expected {
            if bytes[index] == 0 {
                found.append(String(decoding: bytes[start..<index], as: UTF8.self))
                start = index + 1
            }
            index += 1
        }
        return found
    }
}
