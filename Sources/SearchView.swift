import SwiftUI

final class SearchModel: ObservableObject {
    enum Status: Equatable { case loading, ready, problem(String) }

    @Published var state = SearchState()
    @Published var status = Status.loading
    @Published var now = Date()
    var open: (Chat) -> Void = { _ in }
    var close: () -> Void = {}

    @Published var opensTopChat = true // off: choosing a folder only goes to its chats
    var mouseAtRest = NSPoint.zero // where the mouse was at the last key press

    // Return
    func choose() {
        if let chat = state.chosenChat { open(chat) } else if !state.isInsideFolder { chooseFolder() }
    }

    // Return or a click on a folder
    func chooseFolder(_ id: String? = nil) {
        let row = id.flatMap { id in state.results.rows.first { $0.id == id } } ?? state.row
        if opensTopChat, let chat = row?.chats.first { open(chat) } else { state.enterFolder(id) }
    }

    // A list that changes under a still mouse must not move the highlight, only a mouse that moved.
    func pointAt(_ id: String) {
        if NSEvent.mouseLocation != mouseAtRest { state.point(at: id) }
    }
}

struct SearchView: View {
    static let size = CGSize(width: 800, height: 500)
    private static let top = "top of the list"
    @ObservedObject var model: SearchModel
    let field: NSTextField

    var body: some View {
        VStack(spacing: 0) {
            searchBar.frame(height: 58)
            Divider()
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            hints.frame(height: 32)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background(Color(nsColor: .windowBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.primary.opacity(0.15)))
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .medium)).foregroundStyle(.secondary)
            if model.state.isInsideFolder, let folder = model.state.row?.folder {
                Button { model.state.leaveFolder() } label: {
                    Text(folder.name).font(.system(size: 14, weight: .medium)).lineLimit(1).truncationMode(.middle)
                        .padding(.horizontal, 9).padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(0.10)))
                }
                .buttonStyle(.plain).frame(maxWidth: 260).fixedSize(horizontal: true, vertical: false)
                .help("Back to all folders")
            }
            SearchField(model: model, field: field, text: model.state.query,
                        placeholder: model.state.isInsideFolder ? "Narrow these chats" : "Type a folder name")
        }
        .padding(.horizontal, 20)
    }

    @ViewBuilder private var content: some View {
        if case .problem(let text) = model.status {
            message(text)
        } else if model.status == .loading, model.state.folders.isEmpty {
            message("Reading your chats…")
        } else if model.state.results.rows.isEmpty {
            message(model.state.query.isEmpty ? "No open chats." : "Nothing matches “\(model.state.query)”.")
        } else {
            HStack(spacing: 0) {
                folderList.frame(width: 280)
                Divider()
                chatList.frame(maxWidth: .infinity)
            }
        }
    }

    private var folderList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    if model.state.results.byChatTitle { caption("No folder by that name. Chats about it:") }
                    ForEach(model.state.results.rows) { row in
                        FolderRow(folder: row.folder, count: row.count, isSelected: row.id == model.state.folderID,
                                  isActive: !model.state.isInsideFolder, point: { model.pointAt(row.id) },
                                  choose: { model.chooseFolder(row.id) })
                            .id(row.id)
                    }
                }
                .padding(8).id(Self.top)
            }
            .onChange(of: model.state.folderID) { _, id in if let id, !model.state.isPointed { show(id, first: model.state.results.rows.first?.id, proxy) } }
        }
    }

    private var chatList: some View {
        let chats = model.state.chats
        let firstPinned = chats.first { $0.place == 1 }?.id
        let firstScheduled = chats.first(where: \.scheduled)?.id
        let next = model.opensTopChat && !model.state.isInsideFolder ? chats.first?.id : nil
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    if chats.isEmpty { caption("No chat here matches “\(model.state.query)”.") }
                    ForEach(chats) { chat in
                        VStack(alignment: .leading, spacing: 2) {
                            if chat.id == firstPinned { caption("Pinned") }
                            if chat.id == firstScheduled { caption("Scheduled runs") }
                            ChatRow(chat: chat, isSelected: chat.id == model.state.chatID, isNext: chat.id == next, now: model.now) { model.open(chat) }
                        }
                        .id(chat.id)
                    }
                }
                .padding(8).id(Self.top)
            }
            .onChange(of: model.state.chatID) { _, id in if let id { show(id, first: chats.first?.id, proxy) } }
        }
        .id(model.state.folderID) // a new folder starts at the top
    }

    // The first row brings its margin along, so it is never cut off at the top.
    private func show(_ id: String, first: String?, _ proxy: ScrollViewProxy) {
        if id == first { proxy.scrollTo(Self.top, anchor: .top) } else { proxy.scrollTo(id) }
    }

    private var hints: some View {
        HStack(spacing: 18) {
            hint("↑↓", "move")
            if model.state.isInsideFolder {
                hint("↩", "open chat")
                hint("⌫", "all folders")
            } else if model.opensTopChat {
                hint("↩", "open top chat")
                hint("→", "pick a chat")
            } else {
                hint("↩", "go to its chats")
            }
            hint("esc", "close")
            Spacer()
            HStack(spacing: 6) {
                Circle().fill(Color(nsColor: .controlAccentColor)).frame(width: 7, height: 7)
                Text("new since you opened it")
            }
        }
        .font(.system(size: 11)).foregroundStyle(.secondary).padding(.horizontal, 20)
    }

    private func hint(_ key: String, _ meaning: String) -> some View {
        HStack(spacing: 5) { Text(key).fontWeight(.semibold); Text(meaning) }
    }

    private func caption(_ text: String) -> some View {
        Text(text).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
            .padding(.horizontal, 10).padding(.top, 8).padding(.bottom, 4)
    }

    private func message(_ text: String) -> some View {
        Text(text).font(.system(size: 14)).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(40)
    }
}

private struct RowBackground: View {
    let isSelected: Bool
    let isActive: Bool
    let isHovered: Bool
    var body: some View {
        RoundedRectangle(cornerRadius: 7).fill(
            isSelected ? (isActive ? Color(nsColor: .selectedContentBackgroundColor) : Color.primary.opacity(0.12))
                : Color.primary.opacity(isHovered ? 0.06 : 0))
    }
}

private struct FolderRow: View {
    let folder: Folder
    let count: Int
    let isSelected: Bool
    let isActive: Bool
    let point: () -> Void
    let choose: () -> Void
    @State private var isHovered = false

    var body: some View {
        let isBright = isSelected && isActive
        Button(action: choose) {
            HStack(spacing: 8) {
                Image(systemName: folder.path.isEmpty ? "tray" : "folder").font(.system(size: 12))
                    .foregroundStyle(isBright ? Color.white : Color.secondary).frame(width: 18)
                Text(folder.name).font(.system(size: 13.5, weight: .medium)).lineLimit(1).truncationMode(.middle)
                    .foregroundStyle(isBright ? Color.white : Color.primary)
                Spacer(minLength: 8)
                Text(count > 0 ? "\(count)" : "").font(.system(size: 12)).monospacedDigit()
                    .foregroundStyle(isBright ? Color.white.opacity(0.85) : Color.secondary)
            }
            .padding(.horizontal, 10).frame(height: 32)
            .background(RowBackground(isSelected: isSelected, isActive: isActive, isHovered: isHovered))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { isHovered = $0 }
        .task(id: isHovered) { // a short rest, so crossing folders on the way to a chat changes nothing
            guard isHovered, (try? await Task.sleep(for: .milliseconds(160))) != nil else { return }
            point()
        }
        .help(folder.path.isEmpty ? "Chats started without a folder" : (folder.path as NSString).abbreviatingWithTildeInPath)
        .accessibilityLabel("\(folder.name), \(count) chats")
    }
}

private struct ChatRow: View {
    let chat: Chat
    let isSelected: Bool
    let isNext: Bool // the chat that choosing the folder opens
    let now: Date
    let open: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: open) {
            HStack(spacing: 8) {
                Circle().fill(isSelected ? Color.white : Color(nsColor: .controlAccentColor))
                    .frame(width: 7, height: 7).opacity(chat.hasNews ? 1 : 0)
                Text(chat.title).font(.system(size: 13.5)).lineLimit(1).truncationMode(.tail)
                    .foregroundStyle(isSelected ? Color.white : Color.primary)
                if chat.pinned {
                    Image(systemName: "pin.fill").font(.system(size: 9))
                        .foregroundStyle(isSelected ? Color.white.opacity(0.85) : Color.secondary)
                }
                Spacer(minLength: 8)
                Text(Age.text(since: chat.lastActivity, now: now)).font(.system(size: 12)).monospacedDigit()
                    .foregroundStyle(isSelected ? Color.white.opacity(0.85) : Color.secondary)
            }
            .padding(.horizontal, 10).frame(height: 32)
            .background(RowBackground(isSelected: isSelected || isNext, isActive: isSelected, isHovered: isHovered))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { isHovered = $0 }
        .help(chat.title)
        .accessibilityLabel(chat.hasNews ? "\(chat.title), new since you opened it" : chat.title)
    }
}

// The text box. It keeps the keyboard the whole time and turns the arrow, Return and Esc keys into moves.
private struct SearchField: NSViewRepresentable {
    let model: SearchModel
    let field: NSTextField
    let text: String
    let placeholder: String

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    func makeNSView(context: Context) -> NSTextField {
        field.font = .systemFont(ofSize: 19)
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.cell?.wraps = false
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.delegate = context.coordinator
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        if field.placeholderAttributedString?.string != placeholder {
            field.placeholderAttributedString = NSAttributedString(string: placeholder, attributes: [
                .font: NSFont.systemFont(ofSize: 19), .foregroundColor: NSColor.tertiaryLabelColor,
            ])
        }
        guard field.stringValue != text else { return }
        field.stringValue = text
        field.currentEditor()?.selectedRange = NSRange(location: (text as NSString).length, length: 0)
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        private let model: SearchModel
        init(model: SearchModel) { self.model = model }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            model.mouseAtRest = NSEvent.mouseLocation
            model.state.type(field.stringValue)
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
            model.mouseAtRest = NSEvent.mouseLocation
            let caretIsAtEnd = textView.selectedRange().location == (textView.string as NSString).length
            switch command {
            case #selector(NSResponder.moveDown(_:)): model.state.move(1)
            case #selector(NSResponder.moveUp(_:)): model.state.move(-1)
            case #selector(NSResponder.scrollPageDown(_:)), #selector(NSResponder.pageDown(_:)): model.state.move(10)
            case #selector(NSResponder.scrollPageUp(_:)), #selector(NSResponder.pageUp(_:)): model.state.move(-10)
            case #selector(NSResponder.insertNewline(_:)): model.choose()
            case #selector(NSResponder.cancelOperation(_:)): model.close()
            case #selector(NSResponder.insertTab(_:)): if !model.state.isInsideFolder { model.state.enterFolder() }
            case #selector(NSResponder.insertBacktab(_:)): model.state.leaveFolder()
            case #selector(NSResponder.moveRight(_:)) where !model.state.isInsideFolder && caretIsAtEnd: model.state.enterFolder()
            case #selector(NSResponder.moveLeft(_:)) where model.state.isInsideFolder && textView.string.isEmpty,
                 #selector(NSResponder.deleteBackward(_:)) where model.state.isInsideFolder && textView.string.isEmpty:
                model.state.leaveFolder()
            default: return false
            }
            return true
        }
    }
}
