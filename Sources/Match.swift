import Foundation

// Finds folders by a few letters of their name.
enum Match {
    struct Row: Equatable, Identifiable {
        let folder: Folder
        let chats: [Chat]
        var id: String { folder.id }
        var count: Int { chats.filter { !$0.scheduled }.count }
    }

    struct Results: Equatable {
        let rows: [Row]
        let byChatTitle: Bool // no folder has that name, so these are folders with chats about it
    }

    static func folders(_ folders: [Folder], for query: String) -> Results {
        let tokens = tokens(query)
        guard !tokens.isEmpty else { return Results(rows: folders.map { Row(folder: $0, chats: $0.chats) }, byChatTitle: false) }

        let strong = ranked(folders) { score($0.name, tokens: tokens) }
        if !strong.isEmpty { return Results(rows: strong, byChatTitle: false) }

        // A dropped letter ("shopkeper") still finds the folder.
        let whole = tokens.joined()
        let loose = whole.count < 4 ? [] : ranked(folders) { isSubsequence(whole, of: flat($0.name)) ? 1 : 0 }
        if !loose.isEmpty { return Results(rows: loose, byChatTitle: false) }

        // "Sun Auto" is no folder, but the one with the most chats about it is the project meant.
        let about = folders.enumerated().compactMap { offset, folder -> (offset: Int, row: Row)? in
            let chats = chats(folder.chats, for: query)
            return chats.isEmpty ? nil : (offset, Row(folder: folder, chats: chats))
        }.sorted { $0.row.count != $1.row.count ? $0.row.count > $1.row.count : $0.offset < $1.offset }
        return Results(rows: about.map(\.row), byChatTitle: true)
    }

    static func chats(_ chats: [Chat], for query: String) -> [Chat] {
        let wanted = query.split(whereSeparator: \.isWhitespace).map { plain(String($0)) }
        return wanted.isEmpty ? chats : chats.filter { chat in
            let title = plain(chat.title)
            return wanted.allSatisfy(title.contains)
        }
    }

    // Equal scores keep the order given: the folder opened last comes first.
    private static func ranked(_ folders: [Folder], by score: (Folder) -> Int) -> [Row] {
        folders.enumerated().map { (offset: $0.offset, folder: $0.element, score: score($0.element)) }
            .filter { $0.score > 0 }
            .sorted { $0.score != $1.score ? $0.score > $1.score : $0.offset < $1.offset }
            .map { Row(folder: $0.folder, chats: $0.folder.chats) }
    }

    static func score(_ name: String, tokens: [String]) -> Int {
        let whole = score(name, token: tokens.joined())
        if whole > 0 { return whole * 10 }
        // "acme crm" still finds "crm", but only through a whole word of its name: "sun auto" is not "sunz".
        guard !Set(words(name) + [flat(name)]).isDisjoint(with: tokens) else { return 0 }
        return tokens.reduce(0) { $0 + score(name, token: $1) } * 10 / (tokens.count + 1)
    }

    private static func score(_ name: String, token: String) -> Int {
        let flat = flat(name), words = words(name)
        if flat == token { return 100 }
        if flat.hasPrefix(token) { return 90 }
        if words.contains(where: { $0.hasPrefix(token) }) { return 80 }
        if flat.contains(token) { return 70 }
        if token.count >= 2, words.count >= 2, String(words.compactMap(\.first)).hasPrefix(token) { return 60 }
        return 0
    }

    static func tokens(_ query: String) -> [String] {
        query.split(whereSeparator: \.isWhitespace).map { flat(String($0)) }.filter { !$0.isEmpty }
    }

    static func plain(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US"))
    }

    static func flat(_ text: String) -> String { String(plain(text).filter { $0.isLetter || $0.isNumber }) }

    // "delete-my-files" and "AllMyLog" both come apart into their words.
    static func words(_ name: String) -> [String] {
        let letters = Array(name)
        var words: [String] = [], word = ""
        for (index, letter) in letters.enumerated() {
            guard letter.isLetter || letter.isNumber else {
                if !word.isEmpty { words.append(word); word = "" }
                continue
            }
            if let previous = word.last {
                let next = index + 1 < letters.count ? letters[index + 1] : nil
                let startsWord = letter.isUppercase && (previous.isLowercase || (previous.isUppercase && next?.isLowercase == true))
                if startsWord || letter.isNumber != previous.isNumber { words.append(word); word = "" }
            }
            word.append(letter)
        }
        if !word.isEmpty { words.append(word) }
        return words.map(plain)
    }

    static func isSubsequence(_ short: String, of long: String) -> Bool {
        var rest = short[...]
        for letter in long where letter == rest.first { rest.removeFirst() }
        return rest.isEmpty
    }
}
