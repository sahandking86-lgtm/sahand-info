import SwiftUI

struct Folder: Codable, Identifiable, Equatable {
    var name: String
    var tags: [String] = []
    var id: String { name }
}

final class FolderStore: ObservableObject {
    static let shared = FolderStore()
    private let key = "sahand_info_folders_v1"

    @Published var saved: [Folder] = [] {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(saved), forKey: key) }
    }

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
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

    func save(name: String, tags: String) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        let list = tags.split(whereSeparator: { ",،".contains($0) })
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " #")) }
            .filter { !$0.isEmpty }
        if let i = saved.firstIndex(where: { $0.name == clean }) {
            saved[i].tags = list
        } else {
            saved.append(Folder(name: clean, tags: list))
        }
    }

    /// Folders named in a message: "in groceries", "groceries folder" or "#tag".
    func mentioned(in message: String, notes: [Note]) -> [String] {
        let text = message.lowercased()
        return all(notes).filter { folder in
            let n = folder.name.lowercased()
            let phrases = ["\(n) folder", "folder \(n)", "in \(n)", "in my \(n)", "in the \(n)"]
                + folder.tags.map { "#" + $0.lowercased() }
            return phrases.contains { text.contains($0) }
        }.map { $0.name }
    }
}

struct FoldersView: View {
    @EnvironmentObject var notesStore: NotesStore
    @ObservedObject private var folders = FolderStore.shared
    @State private var search = ""
    @State private var adding = false
    @State private var name = ""
    @State private var tags = ""

    var body: some View {
        let query = search.lowercased()
        let list = folders.all(notesStore.notes).filter {
            query.isEmpty || $0.name.lowercased().contains(query) || $0.tags.joined(separator: " ").lowercased().contains(query)
        }
        NavigationStack {
            List {
                if list.isEmpty {
                    Text("No folders yet. Tap + to make one.").foregroundStyle(.secondary)
                }
                ForEach(list) { folder in
                    NavigationLink {
                        FolderDetailView(folderName: folder.name)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Label(folder.name, systemImage: "folder.fill").font(.headline)
                            if !folder.tags.isEmpty {
                                Text(folder.tags.map { "#" + $0 }.joined(separator: " "))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .badge(notesStore.notes.filter { $0.folderName == folder.name }.count)
                }
            }
            .searchable(text: $search, prompt: "Folder or tag")
            .navigationTitle("Folders")
            .toolbar {
                Button {
                    name = ""
                    tags = ""
                    adding = true
                } label: {
                    Image(systemName: "folder.badge.plus")
                }
            }
            .alert("New Folder", isPresented: $adding) {
                TextField("Name, for example Groceries", text: $name)
                TextField("Tags, separated by commas", text: $tags)
                Button("Create") { folders.save(name: name, tags: tags) }
                Button("Cancel", role: .cancel) {}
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
    @State private var editingTags = false
    @State private var tags = ""

    var body: some View {
        let notes = notesStore.notes.filter { $0.folderName == folderName }
            .sorted { $0.dateModified > $1.dateModified }
        List {
            if notes.isEmpty {
                Text("This folder is empty.").foregroundStyle(.secondary)
            }
            ForEach(notes) { note in
                Button {
                    opened = NotesListView.NoteDestination(id: note.id)
                } label: {
                    NoteRowView(note: note)
                }
                .buttonStyle(.plain)
                .swipeActions {
                    Button("Take out") { notesStore.setFolder(note.id, "") }
                }
            }
        }
        .navigationTitle(folderName)
        .navigationDestination(item: $opened) { dest in
            NoteDetailView(noteID: dest.id, startInEditMode: dest.startEditing)
        }
        .toolbar {
            Menu {
                Button("Edit Tags") {
                    tags = folders.saved.first { $0.name == folderName }?.tags.joined(separator: ", ") ?? ""
                    editingTags = true
                }
                Button("Delete Folder (keeps notes)", role: .destructive) {
                    for note in notes { notesStore.setFolder(note.id, "") }
                    folders.saved.removeAll { $0.name == folderName }
                    dismiss()
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            Button {
                var note = Note(title: "", body: "")
                note.folderName = folderName
                notesStore.add(note)
                opened = NotesListView.NoteDestination(id: note.id, startEditing: true)
            } label: {
                Image(systemName: "square.and.pencil")
            }
        }
        .alert("Tags", isPresented: $editingTags) {
            TextField("Tags, separated by commas", text: $tags)
            Button("Save") { folders.save(name: folderName, tags: tags) }
            Button("Cancel", role: .cancel) {}
        }
    }
}
