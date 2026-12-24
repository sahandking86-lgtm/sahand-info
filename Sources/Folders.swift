import SwiftUI

struct Folder: Codable, Identifiable, Equatable {
    var name: String
    var tags: [Tag] = []
    var id: String { name }

    init(name: String, tags: [Tag] = []) {
        self.name = name
        self.tags = tags
    }

    // Reads the older plain-text folder tags too, so nothing is lost.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        if let new = try? c.decode([Tag].self, forKey: .tags) {
            tags = new
        } else {
            tags = ((try? c.decode([String].self, forKey: .tags)) ?? []).map { Tag(english: $0, kurdish: "") }
        }
    }
}

final class FolderStore: ObservableObject {
    static let shared = FolderStore()
    private let key = "sahand_info_folders_v1"

    @Published var saved: [Folder] = [] {
        didSet { if let data = try? JSONEncoder().encode(saved) { Vault.write(data, key) } }
    }

    init() {
        if let data = Vault.read(key),
           let folders = try? JSONDecoder().decode([Folder].self, from: data) {
            saved = folders
        }
    }

    /// Saved folders, plus any folder named on a note (for example after an import).
    func all(_ notes: [Note]) -> [Folder] {
        var list = saved
        for name in notes.map({ $0.folderName }) where !name.isEmpty && !list.contains(where: { $0.name == name }) {
            list.append(Folder(name: name))
        }
        return list.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func create(_ name: String) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !clean.isEmpty && !saved.contains(where: { $0.name == clean }) { saved.append(Folder(name: clean)) }
    }

    func toggleTag(_ name: String, _ tag: Tag) {
        create(name)
        guard let i = saved.firstIndex(where: { $0.name == name }) else { return }
        if saved[i].tags.contains(tag) { saved[i].tags.removeAll { $0 == tag } }
        else { saved[i].tags.append(tag) }
    }

    func removeTag(_ tag: Tag) {
        for i in saved.indices { saved[i].tags.removeAll { $0 == tag } }
    }

    /// Folders named in a message: "in groceries", "groceries folder" or "#tag".
    func mentioned(in message: String, notes: [Note]) -> [String] {
        let text: String = message.lowercased()
        var found: [String] = []
        for folder in all(notes) {
            let n: String = folder.name.lowercased()
            var phrases: [String] = []
            phrases.append("\(n) folder")
            phrases.append("folder \(n)")
            phrases.append("in \(n)")
            phrases.append("in my \(n)")
            phrases.append("in the \(n)")
            for tag in folder.tags {
                let english: String = tag.english.lowercased()
                if !english.isEmpty { phrases.append("#\(english)") }
                if !tag.kurdish.isEmpty { phrases.append("#\(tag.kurdish)") }
            }
            if phrases.contains(where: { text.contains($0) }) { found.append(folder.name) }
        }
        return found
    }
}

struct NoteTile: View {
    @EnvironmentObject var settings: SettingsStore
    let note: Note
    var checked: Bool? = nil

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: note.isPrivate ? "lock.doc.fill" : "doc.text.fill")
                .font(.system(size: 40))
                .foregroundStyle(settings.theme.endColor)
            Text(note.title.isEmpty ? note.previewText : note.title)
                .font(.caption.weight(.semibold))
                .multilineTextAlignment(.center)
                .lineLimit(2)
            TagChips(tags: Array(note.tags.prefix(2)))
        }
        .frame(maxWidth: .infinity, minHeight: 110, alignment: .top)
        .overlay(alignment: .topTrailing) {
            if let checked {
                Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(settings.theme.endColor)
            }
        }
        .contentShape(Rectangle())
    }
}

private let fileColumns = [GridItem(.adaptive(minimum: 110), spacing: 14, alignment: .top)]

struct MoveMenu: View {
    let ids: Set<UUID>
    var title = "Move to"
    var done: () -> Void = {}
    @EnvironmentObject var notesStore: NotesStore

    var body: some View {
        Menu(title) {
            ForEach(FolderStore.shared.all(notesStore.notes)) { folder in
                Button(folder.name) { notesStore.setFolder(ids: ids, folder.name); done() }
            }
            Button("No folder") { notesStore.setFolder(ids: ids, ""); done() }
        }
    }
}

struct NoteGrid: View {
    let notes: [Note]
    let selecting: Bool
    @Binding var selection: Set<UUID>
    var open: (UUID) -> Void

    var body: some View {
        LazyVGrid(columns: fileColumns, spacing: 18) {
            ForEach(notes) { note in
                Button {
                    if selecting { selection.formSymmetricDifference([note.id]) } else { open(note.id) }
                } label: {
                    NoteTile(note: note, checked: selecting ? selection.contains(note.id) : nil)
                }
                .buttonStyle(.plain)
                .draggable(note.id.uuidString)
                .contextMenu { MoveMenu(ids: [note.id]) }
            }
        }
    }
}

struct FoldersView: View {
    @EnvironmentObject var notesStore: NotesStore
    @EnvironmentObject var settings: SettingsStore
    @ObservedObject private var folders = FolderStore.shared
    @State private var search = ""
    @State private var adding = false
    @State private var name = ""
    @State private var selecting = false
    @State private var selection: Set<UUID> = []
    @State private var opened: NotesListView.NoteDestination? = nil
    @State private var tagging: Folder? = nil

    private func matches(_ name: String, _ tags: [Tag]) -> Bool {
        let q = search.lowercased()
        if q.isEmpty { return true }
        var words: [String] = [name]
        for tag in tags { words.append(tag.label) }
        let joined: String = words.joined(separator: " ")
        return joined.lowercased().contains(q)
    }

    var body: some View {
        let list = folders.all(notesStore.notes).filter { matches($0.name, $0.tags) }
        let loose = notesStore.notes.filter { $0.folderName.isEmpty && matches($0.title + " " + $0.body, $0.tags) }
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    LazyVGrid(columns: fileColumns, spacing: 18) {
                        ForEach(list) { folder in
                            NavigationLink {
                                FolderDetailView(folderName: folder.name)
                            } label: {
                                VStack(spacing: 6) {
                                    Image(systemName: "folder.fill")
                                        .font(.system(size: 54))
                                        .foregroundStyle(settings.theme.gradient)
                                    Text(folder.name).font(.caption.weight(.semibold)).lineLimit(2)
                                    Text("\(notesStore.notes.filter { $0.folderName == folder.name }.count) notes")
                                        .font(.caption2).foregroundStyle(.secondary)
                                    TagChips(tags: folder.tags)
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.plain)
                            .contextMenu { Button("Folder Tags", systemImage: "tag") { tagging = folder } }
                            .dropDestination(for: String.self) { items, _ in
                                let ids = Set(items.compactMap { UUID(uuidString: $0) })
                                notesStore.setFolder(ids: ids, folder.name)
                                return !ids.isEmpty
                            }
                        }
                    }
                    if !loose.isEmpty {
                        Text("Notes without a folder").font(.headline)
                        NoteGrid(notes: loose, selecting: selecting, selection: $selection) {
                            opened = NotesListView.NoteDestination(id: $0)
                        }
                    }
                }
                .padding(16)
            }
            .background(LivingBackground())
            .searchable(text: $search, prompt: "Name or tag")
            .navigationTitle("Folders")
            .navigationDestination(item: $opened) { NoteDetailView(noteID: $0.id) }
            .toolbar {
                if selecting && !selection.isEmpty {
                    MoveMenu(ids: selection, title: "Move (\(selection.count))") { selection = []; selecting = false }
                }
                Button(selecting ? "Done" : "Select") { selecting.toggle(); selection = [] }
                Button("New Folder", systemImage: "folder.badge.plus") { name = ""; adding = true }
            }
            .alert("New Folder", isPresented: $adding) {
                TextField("Name, for example Groceries", text: $name)
                Button("Create") { folders.create(name) }
                Button("Cancel", role: .cancel) {}
            }
            .sheet(item: $tagging) { folder in
                TagPickerSheet(selected: folders.saved.first { $0.name == folder.name }?.tags ?? []) {
                    folders.toggleTag(folder.name, $0)
                }
            }
        }
    }
}

struct FolderDetailView: View {
    let folderName: String
    @EnvironmentObject var notesStore: NotesStore
    @ObservedObject private var folders = FolderStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var opened: NotesListView.NoteDestination? = nil
    @State private var selecting = false
    @State private var selection: Set<UUID> = []
    @State private var adding = false
    @State private var tagging = false

    var body: some View {
        let notes = notesStore.notes.filter { $0.folderName == folderName }.sorted { $0.dateModified > $1.dateModified }
        let tags = folders.saved.first { $0.name == folderName }?.tags ?? []
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                TagChips(tags: tags)
                if notes.isEmpty { Text("This folder is empty.").foregroundStyle(.secondary) }
                NoteGrid(notes: notes, selecting: selecting, selection: $selection) {
                    opened = NotesListView.NoteDestination(id: $0)
                }
            }
            .padding(16)
        }
        .background(LivingBackground())
        .navigationTitle(folderName)
        .navigationDestination(item: $opened) { NoteDetailView(noteID: $0.id, startInEditMode: $0.startEditing) }
        .toolbar {
            if selecting && !selection.isEmpty {
                MoveMenu(ids: selection, title: "Move (\(selection.count))") { selection = []; selecting = false }
            }
            Button(selecting ? "Done" : "Select") { selecting.toggle(); selection = [] }
            Button("Add Existing Notes", systemImage: "plus") { adding = true }
            Button("New Note", systemImage: "square.and.pencil") {
                var note = Note(title: "", body: "")
                note.folderName = folderName
                notesStore.add(note)
                opened = NotesListView.NoteDestination(id: note.id, startEditing: true)
            }
            Menu {
                Button("Folder Tags", systemImage: "tag") { tagging = true }
                Button("Delete Folder (keeps notes)", role: .destructive) {
                    notesStore.setFolder(ids: Set(notes.map { $0.id }), "")
                    folders.saved.removeAll { $0.name == folderName }
                    dismiss()
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
        }
        .sheet(isPresented: $adding) { AddNotesSheet(folderName: folderName) }
        .sheet(isPresented: $tagging) {
            TagPickerSheet(selected: tags) { folders.toggleTag(folderName, $0) }
        }
    }
}

struct AddNotesSheet: View {
    let folderName: String
    @EnvironmentObject var notesStore: NotesStore
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var selection: Set<UUID> = []

    var body: some View {
        let q = search.lowercased()
        let notes = notesStore.notes.filter {
            $0.folderName != folderName && (q.isEmpty || $0.title.lowercased().contains(q) || $0.body.lowercased().contains(q))
        }
        NavigationStack {
            ScrollView {
                NoteGrid(notes: notes, selecting: true, selection: $selection) { _ in }
                    .padding(16)
            }
            .searchable(text: $search)
            .navigationTitle("Add Notes")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add (\(selection.count))") {
                        notesStore.setFolder(ids: selection, folderName)
                        dismiss()
                    }
                    .disabled(selection.isEmpty)
                }
            }
        }
    }
}
