import Foundation

// What the search window shows and where the highlight is. Nothing here draws, so all of it can be tested.
struct SearchState {
    private(set) var folders: [Folder] = []
    private(set) var results = Match.Results(rows: [], byChatTitle: false)
    private(set) var query = ""
    private(set) var isInsideFolder = false // typing now narrows the chats of the chosen folder
    private(set) var folderID: String?
    private(set) var chatID: String?
    private(set) var isPointed = false // the mouse chose the folder, so the list must not scroll under it
    private var folderQuery = "" // what was typed to find the folder, for the way back

    var row: Match.Row? { results.rows.first { $0.id == folderID } }

    var chats: [Chat] {
        guard let row else { return [] }
        return isInsideFolder ? Match.chats(row.chats, for: query) : row.chats
    }

    var chosenChat: Chat? { isInsideFolder ? chats.first { $0.id == chatID } : nil }

    mutating func startOver() {
        isInsideFolder = false
        query = ""; folderQuery = ""; chatID = nil
        search()
    }

    // Fresh data arrived: the text and the highlight stay where they are.
    mutating func load(_ folders: [Folder]) {
        let wasOnTop = !isInsideFolder && folderID == results.rows.first?.id
        self.folders = folders
        results = Match.folders(folders, for: isInsideFolder ? folderQuery : query)
        if row == nil {
            if isInsideFolder { isInsideFolder = false; query = folderQuery; chatID = nil }
            folderID = results.rows.first?.id
        } else if wasOnTop {
            folderID = results.rows.first?.id
        }
        if isInsideFolder, chosenChat == nil { chatID = chats.first?.id }
    }

    mutating func type(_ text: String) {
        guard text != query else { return }
        query = text
        if isInsideFolder { chatID = chats.first?.id } else { search() }
    }

    // Resting the mouse on a folder shows its chats.
    mutating func point(at id: String) {
        guard !isInsideFolder, id != folderID, results.rows.contains(where: { $0.id == id }) else { return }
        isPointed = true
        folderID = id
    }

    mutating func move(_ step: Int) {
        isPointed = false
        if isInsideFolder {
            chatID = Self.neighbor(of: chatID, in: chats.map(\.id), step: step)
        } else {
            folderID = Self.neighbor(of: folderID, in: results.rows.map(\.id), step: step)
        }
    }

    mutating func enterFolder(_ id: String? = nil) {
        if let id { folderID = id }
        guard let row else { return }
        if !isInsideFolder { folderQuery = query }
        isInsideFolder = true
        query = ""
        chatID = row.chats.first?.id
    }

    mutating func leaveFolder() {
        guard isInsideFolder else { return }
        isInsideFolder = false
        query = folderQuery
        chatID = nil
    }

    private mutating func search() {
        isPointed = false
        results = Match.folders(folders, for: query)
        folderID = results.rows.first?.id
    }

    private static func neighbor(of id: String?, in ids: [String], step: Int) -> String? {
        guard !ids.isEmpty else { return nil }
        guard let index = ids.firstIndex(where: { $0 == id }) else { return ids.first }
        return ids[min(max(index + step, 0), ids.count - 1)]
    }
}

enum Age {
    static func text(since milliseconds: Double, now: Date) -> String {
        let minutes = Int(max(0, now.timeIntervalSince1970 - milliseconds / 1000) / 60)
        if minutes < 1 { return "now" }
        if minutes < 60 { return "\(minutes)m" }
        if minutes < 60 * 24 { return "\(minutes / 60)h" }
        let days = minutes / (60 * 24)
        return days < 7 ? "\(days)d" : "\(days / 7)w"
    }
}
