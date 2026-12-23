import SwiftUI

struct Tag: Codable, Hashable, Identifiable {
    var english: String
    var kurdish: String
    var id: String { english + "\n" + kurdish }
    var label: String { kurdish.isEmpty ? english : "\(english)-\(kurdish)" }
}

final class TagStore: ObservableObject {
    static let shared = TagStore()
    private let key = "sahand_info_tags_v1"
    @Published var saved: [Tag] = [] {
        didSet { if let data = try? JSONEncoder().encode(saved) { Vault.write(data, key) } }
    }

    init() {
        if let data = Vault.read(key),
           let tags = try? JSONDecoder().decode([Tag].self, from: data) { saved = tags }
    }

    /// Saved tags, plus any found on notes or folders (for example after an import).
    func all(_ notes: [Note]) -> [Tag] {
        var set = Set(saved)
        notes.forEach { set.formUnion($0.tags) }
        FolderStore.shared.saved.forEach { set.formUnion($0.tags) }
        return set.sorted { $0.english.localizedCaseInsensitiveCompare($1.english) == .orderedAscending }
    }

    func add(_ tag: Tag) {
        if !saved.contains(tag) { saved.append(tag) }
    }
}

/// Pointed label shape that grows with its text.
struct TagShape: Shape {
    func path(in r: CGRect) -> Path {
        let tip = r.height * 0.45, c = r.height * 0.3
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.midY))
        p.addLine(to: CGPoint(x: r.minX + tip, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - c, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY + c), control: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - c))
        p.addQuadCurve(to: CGPoint(x: r.maxX - c, y: r.maxY), control: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + tip, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

struct TagChip: View {
    @EnvironmentObject var settings: SettingsStore
    let tag: Tag
    var on = true

    var body: some View {
        HStack(spacing: 5) {
            Circle().frame(width: 5, height: 5)
            Text(tag.label).lineLimit(1)
        }
        .font(.caption2.weight(.bold))
        .foregroundStyle(on ? Color.white : settings.theme.endColor)
        .padding(.leading, 10)
        .padding(.trailing, 10)
        .padding(.vertical, 5)
        .background(TagShape().fill(on ? AnyShapeStyle(settings.theme.gradient) : AnyShapeStyle(settings.theme.endColor.opacity(0.15))))
    }
}

/// Lays chips out in rows and wraps them.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    private func arrange(_ width: CGFloat, _ views: Subviews) -> (frames: [CGRect], size: CGSize) {
        var frames: [CGRect] = []
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0
        for view in views {
            var s = view.sizeThatFits(.unspecified)
            s.width = min(s.width, width)
            if x > 0 && x + s.width > width { x = 0; y += row + spacing; row = 0 }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: s))
            x += s.width + spacing
            row = max(row, s.height)
            widest = max(widest, x - spacing)
        }
        return (frames, CGSize(width: widest, height: y + row))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(proposal.width ?? .infinity, subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, f) in zip(subviews, arrange(bounds.width, subviews).frames) {
            view.place(at: CGPoint(x: bounds.minX + f.minX, y: bounds.minY + f.minY), proposal: ProposedViewSize(f.size))
        }
    }
}

struct TagChips: View {
    let tags: [Tag]
    var body: some View {
        FlowLayout { ForEach(tags) { TagChip(tag: $0) } }
    }
}

struct NewTagSheet: View {
    var onSave: (Tag) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var english = ""
    @State private var kurdish = ""
    @State private var askKurdish = false

    private func trimmed(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                if askKurdish {
                    Section("Now write it in Kurdish") {
                        TextField("وشەی نهێنی", text: $kurdish)
                            .environment(\.layoutDirection, .rightToLeft)
                    }
                } else {
                    Section("Write the tag in English") {
                        TextField("passwords", text: $english)
                    }
                }
                if !trimmed(english).isEmpty {
                    Section("Preview") { TagChip(tag: Tag(english: trimmed(english), kurdish: trimmed(kurdish))) }
                }
            }
            .navigationTitle("New Tag")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(askKurdish ? "Back" : "Cancel") {
                        if askKurdish { askKurdish = false } else { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(askKurdish ? "Save" : "Next") {
                        if askKurdish {
                            onSave(Tag(english: trimmed(english), kurdish: trimmed(kurdish)))
                            dismiss()
                        } else {
                            askKurdish = true
                        }
                    }
                    .disabled(trimmed(askKurdish ? kurdish : english).isEmpty)
                }
            }
        }
    }
}

struct TagPickerSheet: View {
    let selected: [Tag]
    var toggle: (Tag) -> Void
    @EnvironmentObject var notesStore: NotesStore
    @ObservedObject var tags = TagStore.shared
    @Environment(\.dismiss) var dismiss
    @State var adding = false

    var body: some View {
        NavigationStack {
            List {
                Button("New Tag", systemImage: "plus") { adding = true }
                ForEach(tags.all(notesStore.notes)) { tag in
                    Button { toggle(tag) } label: {
                        HStack {
                            TagChip(tag: tag, on: selected.contains(tag))
                            Spacer()
                            if selected.contains(tag) { Image(systemName: "checkmark") }
                        }
                    }
                }
            }
            .navigationTitle("Tags")
            .toolbar { Button("Done") { dismiss() } }
            .sheet(isPresented: $adding) {
                NewTagSheet { tag in
                    tags.add(tag)
                    if !selected.contains(tag) { toggle(tag) }
                }
            }
        }
    }
}

struct NoteTagsBar: View {
    let noteID: UUID
    @EnvironmentObject var notesStore: NotesStore
    @State var picking = false

    var body: some View {
        let tags = notesStore.notes.first { $0.id == noteID }?.tags ?? []
        FlowLayout {
            ForEach(tags) { TagChip(tag: $0) }
            Button("Tags", systemImage: "tag") { picking = true }
                .font(.caption.weight(.semibold))
        }
        .sheet(isPresented: $picking) {
            TagPickerSheet(selected: tags) { notesStore.toggleTag(noteID, $0) }
        }
    }
}

struct TagFilterRow: View {
    @Binding var selection: Set<Tag>
    @EnvironmentObject var notesStore: NotesStore

    var body: some View {
        let used = TagStore.shared.all(notesStore.notes).filter { tag in notesStore.notes.contains { $0.tags.contains(tag) } }
        if !used.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(used) { tag in
                        Button { selection.formSymmetricDifference([tag]) } label: {
                            TagChip(tag: tag, on: selection.contains(tag))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
            }
        }
    }
}

struct TagsSettingsView: View {
    @EnvironmentObject var notesStore: NotesStore
    @ObservedObject private var tags = TagStore.shared
    @State private var adding = false

    var body: some View {
        List {
            ForEach(tags.all(notesStore.notes)) { tag in
                TagChip(tag: tag)
                    .swipeActions {
                        Button("Delete", role: .destructive) {
                            notesStore.removeTag(tag)
                            FolderStore.shared.removeTag(tag)
                            tags.saved.removeAll { $0 == tag }
                        }
                    }
            }
        }
        .navigationTitle("Tags")
        .toolbar { Button("New Tag", systemImage: "plus") { adding = true } }
        .sheet(isPresented: $adding) { NewTagSheet { tags.add($0) } }
    }
}
