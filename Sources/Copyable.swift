import SwiftUI
import UIKit

/// A piece of a note that was marked with "COPY MATERIAL".
struct CopyItem: Codable, Hashable, Identifiable {
    var id = UUID()
    var text: String
    var location: Int
    var hidden: Bool? = nil

    /// Dots by default, except for email addresses.
    var isHidden: Bool {
        if let hidden { return hidden }
        let email = #"^[^\s@]+@[^\s@]+\.[A-Za-z]{2,}$"#
        return text.range(of: email, options: .regularExpression) == nil
    }
}

/// Read-only text with the normal iOS selection handles and an extra menu button.
struct SelectableText: UIViewRepresentable {
    let text: String
    var highlight: String?
    var highlightColor: Color
    var onMark: (NSRange) -> Void
    var onRemind: (NSRange) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.isEditable = false
        view.isScrollEnabled = false
        view.backgroundColor = .clear
        view.textContainerInset = .zero
        view.textContainer.lineFragmentPadding = 0
        view.delegate = context.coordinator
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        context.coordinator.parent = self
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 5
        let styled = NSMutableAttributedString(string: text, attributes: [
            .font: UIFont.preferredFont(forTextStyle: .body),
            .foregroundColor: UIColor.label,
            .paragraphStyle: paragraph
        ])
        if let highlight, !highlight.isEmpty {
            let range = (text as NSString).range(of: highlight, options: .caseInsensitive)
            if range.location != NSNotFound {
                styled.addAttribute(.backgroundColor, value: UIColor(highlightColor).withAlphaComponent(0.45), range: range)
            }
        }
        // Only replace when changed, so a selection is not lost.
        if !view.attributedText.isEqual(to: styled) { view.attributedText = styled }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        var width = proposal.width ?? 320
        if !width.isFinite { width = 320 }
        let size = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: size.height)
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: SelectableText
        init(_ parent: SelectableText) { self.parent = parent }

        func textView(_ textView: UITextView, editMenuForTextIn range: NSRange,
                      suggestedActions: [UIMenuElement]) -> UIMenu? {
            guard range.length > 0 else { return UIMenu(children: suggestedActions) }
            let mark = UIAction(title: "COPY MATERIAL", image: UIImage(systemName: "sparkles")) { [weak self, weak textView] _ in
                self?.parent.onMark(range)
                textView?.selectedRange = NSRange(location: 0, length: 0)
            }
            let remind = UIAction(title: "SET REMINDER", image: UIImage(systemName: "bell.badge")) { [weak self, weak textView] _ in
                self?.parent.onRemind(range)
                textView?.selectedRange = NSRange(location: 0, length: 0)
            }
            return UIMenu(children: [mark, remind] + suggestedActions)
        }
    }
}

/// The glowing box: the text and its Copy button together.
struct CopyBox: View {
    let text: String
    let hidden: Bool
    var toggleHidden: () -> Void
    var remove: () -> Void
    @EnvironmentObject var settings: SettingsStore
    @State private var copied = false
    @State private var glow = false
    @State private var revealed = false

    var body: some View {
        HStack(spacing: 12) {
            // Always eight dots, so the length is not given away.
            Text(hidden && !revealed ? "••••••••" : text)
                .font(.system(.body, design: .monospaced).weight(.medium))
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)
            if hidden {
                Button {
                    withAnimation(.snappy) { revealed.toggle() }
                } label: {
                    Image(systemName: revealed ? "eye.slash.fill" : "eye.fill")
                        .contentTransition(.symbolEffect(.replace))
                        .foregroundStyle(settings.theme.endColor)
                        .frame(width: 40, height: 40)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(revealed ? "Hide" : "Show")
            }
            Button(action: copy) {
                Image(systemName: copied ? "checkmark" : "doc.on.doc.fill")
                    .contentTransition(.symbolEffect(.replace))
                    .font(.body.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(settings.theme.gradient, in: Circle())
                    .scaleEffect(copied ? 1.15 : 1)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Copy")
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .padding(.vertical, 8)
        .background {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(.secondarySystemGroupedBackground))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(settings.theme.gradient.opacity(0.16)))
                .shadow(color: settings.theme.endColor.opacity(glow ? 0.65 : 0.25), radius: glow ? 16 : 7)
        }
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(settings.theme.gradient, lineWidth: 1.5))
        .overlay(alignment: .top) {
            if copied {
                Label("Text copied", systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(settings.theme.gradient, in: Capsule())
                    .fixedSize()
                    .offset(y: -32)
                    .transition(.move(edge: .bottom).combined(with: .opacity).combined(with: .scale(scale: 0.6)))
                    .allowsHitTesting(false)
            }
        }
        .contextMenu {
            Button(hidden ? "Always show" : "Hide as dots", systemImage: hidden ? "eye" : "eye.slash") {
                revealed = false
                toggleHidden()
            }
            Button("Remove copy box", systemImage: "xmark", role: .destructive, action: remove)
        }
        .sensoryFeedback(.success, trigger: copied) { _, now in now }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { glow = true }
        }
        .transition(.scale(scale: 0.8).combined(with: .opacity))
    }

    private func copy() {
        // localOnly: the text is not shared to your other devices.
        UIPasteboard.general.setItems([["public.utf8-plain-text": text]], options: [.localOnly: true])
        withAnimation(.spring(response: 0.35, dampingFraction: 0.55)) { copied = true }
        Task {
            try? await Task.sleep(for: .seconds(1.6))
            withAnimation(.snappy) { copied = false }
        }
    }
}

/// Note text in reading mode, with copy boxes where text was marked.
struct MaterialNoteText: View {
    let noteID: UUID
    var highlight: String?
    var highlightColor: Color
    @EnvironmentObject var notesStore: NotesStore

    struct Excerpt: Identifiable {
        let id = UUID()
        let text: String
    }
    @State var reminding: Excerpt? = nil

    private struct Piece: Identifiable {
        let id: String
        let text: String
        let offset: Int
        let item: CopyItem?
    }

    private func pieces(_ note: Note) -> [Piece] {
        let body = note.body as NSString
        var found: [(range: NSRange, item: CopyItem)] = []
        for item in note.materials {
            var best: NSRange? = nil
            var search = NSRange(location: 0, length: body.length)
            while search.length > 0 {
                let hit = body.range(of: item.text, options: .literal, range: search)
                if hit.location == NSNotFound { break }
                let free = !found.contains { NSIntersectionRange($0.range, hit).length > 0 }
                let closer: Bool = best.map { abs(hit.location - item.location) < abs($0.location - item.location) } ?? true
                if free && closer {
                    best = hit
                }
                let next = hit.location + 1
                search = NSRange(location: next, length: body.length - next)
            }
            if let best { found.append((range: best, item: item)) }
        }
        found.sort { $0.range.location < $1.range.location }

        var result: [Piece] = []
        var cursor = 0
        func addPlain(_ end: Int) {
            guard end > cursor else { return }
            let raw = body.substring(with: NSRange(location: cursor, length: end - cursor))
            let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty else { return }
            let lead = (raw as NSString).range(of: clean).location
            result.append(Piece(id: "t\(cursor)", text: clean, offset: cursor + lead, item: nil))
        }
        for entry in found {
            addPlain(entry.range.location)
            result.append(Piece(id: entry.item.id.uuidString, text: entry.item.text, offset: entry.range.location, item: entry.item))
            cursor = entry.range.location + entry.range.length
        }
        addPlain(body.length)
        return result
    }

    private func mark(_ range: NSRange, in piece: Piece) {
        let raw = (piece.text as NSString).substring(with: range)
        let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines) // no stray spaces
        guard !clean.isEmpty, var note = notesStore.notes.first(where: { $0.id == noteID }) else { return }
        let lead = (raw as NSString).range(of: clean).location
        note.materials.append(CopyItem(text: clean, location: piece.offset + range.location + lead))
        withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { notesStore.update(note) }
    }

    private func toggleHidden(_ item: CopyItem) {
        guard var note = notesStore.notes.first(where: { $0.id == noteID }),
              let index = note.materials.firstIndex(where: { $0.id == item.id }) else { return }
        note.materials[index].hidden = !item.isHidden
        notesStore.update(note)
    }

    private func remove(_ item: CopyItem) {
        guard var note = notesStore.notes.first(where: { $0.id == noteID }) else { return }
        note.materials.removeAll { $0.id == item.id }
        withAnimation(.snappy) { notesStore.update(note) }
    }

    var body: some View {
        if let note = notesStore.notes.first(where: { $0.id == noteID }) {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(pieces(note)) { piece in
                    if let item = piece.item {
                        CopyBox(text: item.text, hidden: item.isHidden,
                                toggleHidden: { toggleHidden(item) }, remove: { remove(item) })
                    } else {
                        SelectableText(text: piece.text, highlight: highlight, highlightColor: highlightColor,
                                       onMark: { mark($0, in: piece) },
                                       onRemind: { range in
                                           let picked: String = (piece.text as NSString).substring(with: range)
                                           reminding = Excerpt(text: picked.trimmingCharacters(in: .whitespacesAndNewlines))
                                       })
                    }
                }
                if note.materials.isEmpty && !note.body.isEmpty {
                    Label("Double-tap a word, drag the handles, then tap COPY MATERIAL or SET REMINDER.", systemImage: "hand.tap")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .sheet(item: $reminding) { ReminderSheet(noteID: noteID, excerpt: $0.text) }
        }
    }
}
