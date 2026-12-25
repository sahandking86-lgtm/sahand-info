import SwiftUI
import UserNotifications
import UIKit
import UniformTypeIdentifiers

// MARK: - Design System

private enum Layout {
    static let cornerRadius: CGFloat = 20
}

enum AppTheme: String, CaseIterable, Identifiable, Codable {
    case classic, sunset, forest, ocean, rose, amber, mint, berry, slate, plum

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .classic: return "Classic"
        case .sunset: return "Sunset"
        case .forest: return "Forest"
        case .ocean: return "Ocean"
        case .rose: return "Rose"
        case .amber: return "Amber"
        case .mint: return "Mint"
        case .berry: return "Berry"
        case .slate: return "Slate"
        case .plum: return "Plum"
        }
    }

    var startColor: Color {
        switch self {
        case .classic: return Color(red: 0.31, green: 0.27, blue: 0.90)
        case .sunset: return Color(red: 0.86, green: 0.24, blue: 0.28)
        case .forest: return Color(red: 0.05, green: 0.37, blue: 0.27)
        case .ocean: return Color(red: 0.03, green: 0.35, blue: 0.66)
        case .rose: return Color(red: 0.74, green: 0.16, blue: 0.42)
        case .amber: return Color(red: 0.68, green: 0.36, blue: 0.02)
        case .mint: return Color(red: 0.02, green: 0.46, blue: 0.42)
        case .berry: return Color(red: 0.45, green: 0.06, blue: 0.32)
        case .slate: return Color(red: 0.20, green: 0.26, blue: 0.36)
        case .plum: return Color(red: 0.32, green: 0.12, blue: 0.45)
        }
    }

    var endColor: Color {
        switch self {
        case .classic: return Color(red: 0.55, green: 0.30, blue: 0.86)
        case .sunset: return Color(red: 0.93, green: 0.45, blue: 0.12)
        case .forest: return Color(red: 0.17, green: 0.55, blue: 0.32)
        case .ocean: return Color(red: 0.02, green: 0.55, blue: 0.66)
        case .rose: return Color(red: 0.89, green: 0.34, blue: 0.50)
        case .amber: return Color(red: 0.84, green: 0.52, blue: 0.02)
        case .mint: return Color(red: 0.05, green: 0.60, blue: 0.48)
        case .berry: return Color(red: 0.70, green: 0.15, blue: 0.50)
        case .slate: return Color(red: 0.38, green: 0.46, blue: 0.58)
        case .plum: return Color(red: 0.55, green: 0.28, blue: 0.66)
        }
    }

    var gradient: LinearGradient {
        LinearGradient(colors: [startColor, endColor], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// Soft card: gentle fill, wide diffuse shadow, and a hairline border so cards
/// stay visible in dark mode too.
private struct CardBackground: ViewModifier {
    var cornerRadius: CGFloat = Layout.cornerRadius

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color(.secondarySystemGroupedBackground))
                    .shadow(color: .black.opacity(0.05), radius: 14, x: 0, y: 6)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.05), lineWidth: 1)
            )
    }
}

extension View {
    func cardBackground(cornerRadius: CGFloat = Layout.cornerRadius) -> some View {
        modifier(CardBackground(cornerRadius: cornerRadius))
    }
}

/// Soft out-of-focus theme-colored glows floating over the system grouped background.
/// Gives every tab a modern, ambient feel that follows the user's chosen theme.
private struct AmbientBackground: View {
    var body: some View { LivingBackground() }
}

/// The colored "book spine" on the edge of notes and answers.
struct Spine: ViewModifier {
    @EnvironmentObject var settings: SettingsStore
    var radius: CGFloat = 20
    var muted = false

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .leading) {
                Rectangle()
                    .fill(muted ? AnyShapeStyle(Color.secondary) : AnyShapeStyle(settings.theme.gradient))
                    .frame(width: 5)
            }
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

private struct SelectablePill: View {
    @EnvironmentObject private var settings: SettingsStore
    let title: String
    var systemImage: String? = nil
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.caption.weight(.semibold))
                }
                Text(title)
                    .font(.subheadline.weight(.semibold))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .background {
                Capsule()
                    .fill(isSelected
                          ? AnyShapeStyle(settings.theme.gradient)
                          : AnyShapeStyle(Color(.secondarySystemGroupedBackground)))
                    .shadow(color: isSelected ? settings.theme.endColor.opacity(0.35) : .clear, radius: 8, x: 0, y: 4)
            }
            .overlay {
                Capsule()
                    .strokeBorder(Color.primary.opacity(isSelected ? 0 : 0.07), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
    }
}

/// Horizontally scrolling "All + each category" chips row shared by the Notes and Date tabs.
private struct CategoryChipsRow: View {
    let categories: [String]
    @Binding var selection: String?
    var allLabel: String = "All"

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                SelectablePill(title: allLabel, isSelected: selection == nil) { selection = nil }
                ForEach(categories, id: \.self) { category in
                    SelectablePill(title: category, isSelected: selection == category) { selection = category }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
    }
}

/// Little spring when a button is pressed — used on the FAB and the send button.
private struct ScaleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.90 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.55), value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed)
    }
}

/// Three bouncing dots shown while the AI is thinking, instead of a static "Thinking…" label.
private struct TypingIndicator: View {
    @State private var isAnimating = false

    var body: some View {
        HStack {
            HStack(spacing: 5) {
                ForEach(0..<3, id: \.self) { index in
                    Circle()
                        .fill(Color.secondary)
                        .frame(width: 7, height: 7)
                        .scaleEffect(isAnimating ? 1 : 0.55)
                        .opacity(isAnimating ? 1 : 0.35)
                        .animation(
                            .easeInOut(duration: 0.55).repeatForever().delay(Double(index) * 0.15),
                            value: isAnimating
                        )
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 13)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            Spacer(minLength: 48)
        }
        .onAppear { isAnimating = true }
    }
}

private let relativeDateFormatter: RelativeDateTimeFormatter = {
    let formatter = RelativeDateTimeFormatter()
    formatter.unitsStyle = .abbreviated
    return formatter
}()

private let absoluteDateFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.dateStyle = .medium
    formatter.timeStyle = .short
    return formatter
}()

// MARK: - Model

struct Note: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var body: String
    var categoryEnglish: String = ""
    var categoryKurdish: String = ""
    var reminderDate: Date? = nil
    var isReminderCompleted: Bool = false
    var dateCreated: Date = Date()
    var dateModified: Date = Date()
    var isPrivate: Bool = false
    var folderName: String = ""
    var tags: [Tag] = []
    var materials: [CopyItem] = []
    var reminders: [NoteReminder] = []

    init(title: String, body: String) {
        self.title = title
        self.body = body
    }

    // Custom decoding so older exported backups (made before categories/reminders existed)
    // still import cleanly — Swift's auto-synthesized Decodable does NOT fall back to a
    // property's default value when a key is simply missing from the JSON; it would throw
    // instead. Every field added after the original title/body/dateCreated/dateModified is
    // decoded as optional here, defaulting exactly like a freshly created Note would.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try container.decode(String.self, forKey: .title)
        body = try container.decode(String.self, forKey: .body)
        categoryEnglish = try container.decodeIfPresent(String.self, forKey: .categoryEnglish) ?? ""
        categoryKurdish = try container.decodeIfPresent(String.self, forKey: .categoryKurdish) ?? ""
        reminderDate = try container.decodeIfPresent(Date.self, forKey: .reminderDate)
        isReminderCompleted = try container.decodeIfPresent(Bool.self, forKey: .isReminderCompleted) ?? false
        dateCreated = try container.decodeIfPresent(Date.self, forKey: .dateCreated) ?? Date()
        dateModified = try container.decodeIfPresent(Date.self, forKey: .dateModified) ?? Date()
        isPrivate = try container.decodeIfPresent(Bool.self, forKey: .isPrivate) ?? false
        folderName = try container.decodeIfPresent(String.self, forKey: .folderName) ?? ""
        tags = try container.decodeIfPresent([Tag].self, forKey: .tags) ?? []
        materials = try container.decodeIfPresent([CopyItem].self, forKey: .materials) ?? []
        reminders = try container.decodeIfPresent([NoteReminder].self, forKey: .reminders) ?? []
    }
}

extension Note {
    var previewText: String {
        var shown: String = body
        // Hidden copy material never shows in note previews.
        for item in materials where item.isHidden {
            shown = shown.replacingOccurrences(of: item.text, with: "••••••••")
        }
        let trimmed = shown.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "No additional text" }
        return trimmed.replacingOccurrences(of: "\n", with: " ")
    }
}

// MARK: - Notes persistence

final class NotesStore: ObservableObject {
    @Published var notes: [Note] = [] {
        didSet { save() }
    }

    private let storageKey = "sahand_info_notes_v1"

    init() {
        load()
        if notes.isEmpty && !Vault.exists(storageKey) {
            notes = [
                Note(
                    title: "Welcome",
                    body: "This is your first note. Tap the pencil icon to edit it, or tap + on the Notes tab to add a new one.\n\nTry writing something like:\n10/10/2025 Abc Restaurant entry = 20$\n\nThen go to the Ask tab and type: how much does abc restaurant entry cost?"
                )
            ]
        }
    }

    func add(_ note: Note) {
        notes.append(note)
    }

    func update(_ note: Note) {
        guard let index = notes.firstIndex(where: { $0.id == note.id }) else { return }
        notes[index] = note
    }

    func setPrivate(_ ids: Set<UUID>, _ value: Bool) {
        var changed = notes
        for index in changed.indices where ids.contains(changed[index].id) {
            changed[index].isPrivate = value
        }
        notes = changed
    }

    func setFolder(_ id: UUID, _ folder: String) {
        guard let index = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[index].folderName = folder
    }

    func setFolder(ids: Set<UUID>, _ folder: String) {
        var changed = notes
        for i in changed.indices where ids.contains(changed[i].id) { changed[i].folderName = folder }
        notes = changed
    }

    func toggleTag(_ id: UUID, _ tag: Tag) {
        guard let i = notes.firstIndex(where: { $0.id == id }) else { return }
        if notes[i].tags.contains(tag) { notes[i].tags.removeAll { $0 == tag } }
        else { notes[i].tags.append(tag) }
    }

    func removeTag(_ tag: Tag) {
        var changed = notes
        for i in changed.indices { changed[i].tags.removeAll { $0 == tag } }
        notes = changed
    }

    func delete(ids: [UUID]) {
        notes.removeAll { ids.contains($0.id) }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(notes) {
            Vault.write(data, storageKey)
            ReminderCenter.sync(notes)
        }
    }

    private func load() {
        guard let data = Vault.read(storageKey) else { return }
        guard let decoded = try? JSONDecoder().decode([Note].self, from: data) else {
            // Saved notes exist but can't be read: keep a copy before anything overwrites them.
            let name = "SahandInfo-unreadable-\(Int(Date().timeIntervalSince1970)).json"
            _ = writeSafetyFile(data, name: name)
            return
        }
        notes = decoded
    }

    private func writeSafetyFile(_ data: Data, name: String) -> Bool {
        guard let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return false }
        do {
            guard let locked = Vault.backup(data) else { return false }
            try locked.write(to: folder.appendingPathComponent(name), options: .atomic)
            return true
        } catch {
            return false
        }
    }

    /// Merges a backup into the current notes. Nothing is deleted, and an older
    /// copy in the backup never replaces a newer note. Saves only once.
    /// Returns nil (and changes nothing) if the safety copy can't be written.
    func merge(_ imported: [Note]) -> (added: Int, updated: Int, kept: Int)? {
        guard let current = try? JSONEncoder().encode(notes),
              writeSafetyFile(current, name: "SahandInfo-before-import.json") else { return nil }

        var merged = notes
        var positions: [UUID: Int] = [:]
        for (index, note) in merged.enumerated() { positions[note.id] = index }

        var added = 0, updated = 0, kept = 0
        for note in imported {
            if let index = positions[note.id] {
                if note.dateModified > merged[index].dateModified {
                    var newer = note
                    newer.isPrivate = note.isPrivate || merged[index].isPrivate
                    if newer.folderName.isEmpty { newer.folderName = merged[index].folderName }
                    if newer.tags.isEmpty { newer.tags = merged[index].tags }
                    if newer.materials.isEmpty { newer.materials = merged[index].materials }
                    if newer.reminders.isEmpty { newer.reminders = merged[index].reminders }
                    merged[index] = newer
                    updated += 1
                } else {
                    if note.isPrivate { merged[index].isPrivate = true }
                    if merged[index].folderName.isEmpty { merged[index].folderName = note.folderName }
                    if merged[index].tags.isEmpty { merged[index].tags = note.tags }
                    kept += 1
                }
            } else {
                positions[note.id] = merged.count
                merged.append(note)
                added += 1
            }
        }
        notes = merged
        return (added, updated, kept)
    }
}

// MARK: - Settings

enum AnswerMode: String, Codable, CaseIterable, Identifiable {
    case aiAnswer
    case jumpAndHighlight

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .aiAnswer: return "AI Answer"
        case .jumpAndHighlight: return "Jump & Highlight"
        }
    }

    var explanation: String {
        switch self {
        case .aiAnswer:
            return "Shows a short written answer plus a tappable note card."
        case .jumpAndHighlight:
            return "Jumps straight into the matching note and highlights the answer."
        }
    }
}

final class SettingsStore: ObservableObject {
    @Published var answerMode: AnswerMode {
        didSet {
            UserDefaults.standard.set(answerMode.rawValue, forKey: storageKey)
        }
    }

    @Published var useOnlineAI: Bool {
        didSet {
            UserDefaults.standard.set(useOnlineAI, forKey: onlineStorageKey)
        }
    }

    @Published var deepSeekAPIKey: String {
        didSet {
            UserDefaults.standard.set(deepSeekAPIKey, forKey: apiKeyStorageKey)
        }
    }

    @Published var notePattern: String {
        didSet {
            UserDefaults.standard.set(notePattern, forKey: notePatternStorageKey)
        }
    }

    @Published var theme: AppTheme {
        didSet {
            UserDefaults.standard.set(theme.rawValue, forKey: themeStorageKey)
        }
    }

    private let storageKey = "sahand_info_answer_mode_v1"
    private let onlineStorageKey = "sahand_info_use_online_ai_v1"
    private let apiKeyStorageKey = "sahand_info_deepseek_api_key_v1"
    private let notePatternStorageKey = "sahand_info_note_pattern_v1"
    private let themeStorageKey = "sahand_info_theme_v1"

    init() {
        if let raw = UserDefaults.standard.string(forKey: storageKey),
           let mode = AnswerMode(rawValue: raw) {
            answerMode = mode
        } else {
            answerMode = .aiAnswer
        }
        useOnlineAI = UserDefaults.standard.bool(forKey: onlineStorageKey)
        deepSeekAPIKey = UserDefaults.standard.string(forKey: apiKeyStorageKey) ?? ""
        notePattern = UserDefaults.standard.string(forKey: notePatternStorageKey) ?? ""
        if let rawTheme = UserDefaults.standard.string(forKey: themeStorageKey),
           let savedTheme = AppTheme(rawValue: rawTheme) {
            theme = savedTheme
        } else {
            theme = .classic
        }
    }
}

// MARK: - Question answering engine

struct AnswerResult: Equatable {
    let matchedNote: Note
    let matchedLine: String
    let extractedAnswer: String
    let sentence: String
}

enum QuestionAnswerer {

    static let stopWords: Set<String> = [
        "the", "a", "an", "is", "are", "was", "were", "do", "does", "did",
        "how", "what", "when", "where", "who", "why", "which", "much", "many",
        "of", "for", "in", "on", "at", "to", "and", "or", "i", "you", "it",
        "this", "that", "my", "your", "me", "will", "can", "could", "would",
        "should", "about", "tell"
    ]

    static let synonyms: [String: Set<String>] = [
        "cost": ["cost", "costs", "price", "prices", "fee", "fees", "charge", "charges", "entry", "amount", "paid", "pay", "expensive"],
        "price": ["price", "cost", "costs", "fee", "charge", "amount"],
        "when": ["when", "date", "day", "time", "last"],
        "date": ["date", "day", "when", "time"],
        "phone": ["phone", "number", "call", "contact"],
        "where": ["where", "location", "address", "place"],
        "who": ["who", "name", "person"]
    ]

    static let moneyHints: Set<String> = ["cost", "costs", "price", "prices", "fee", "fees", "charge", "charges", "dollar", "dollars", "usd", "pay", "paid", "expensive", "amount"]
    static let dateHints: Set<String> = ["when", "date", "day", "time", "last"]
    static let phoneHints: Set<String> = ["phone", "call", "contact"]
    static let percentHints: Set<String> = ["percent", "percentage", "rate"]

    // Hoisted so extraction and line-scoring share the same pattern set.
    static let moneyPatterns = [
        #"\$\s?\d+(?:[.,]\d+)?"#,
        #"\d+(?:[.,]\d+)?\s?(?:\$|dollars|usd)"#
    ]
    static let percentPatterns = [#"\d+(?:\.\d+)?\s?%"#]
    static let datePatterns = [#"\d{1,2}[\/\-]\d{1,2}[\/\-]\d{2,4}"#]
    static let phonePatterns = [#"\d{3}[-.\s]?\d{3}[-.\s]?\d{4}"#]
    static let numberPatterns = [#"\d+(?:\.\d+)?"#]

    /// What kind of value the question is actually asking for. Knowing this lets
    /// extraction go straight for the right pattern in the line — a date, a price, a
    /// phone number — instead of guessing from position (e.g. "whatever's after the
    /// '=' sign"), which breaks the moment a line has more than one kind of value on it.
    enum ValueCategory {
        case date, phone, percent, money, generic
    }

    static func tokenize(_ text: String) -> [String] {
        let lowered = text.lowercased()
        var cleaned = ""
        for scalar in lowered.unicodeScalars {
            if CharacterSet.alphanumerics.contains(scalar) {
                cleaned.unicodeScalars.append(scalar)
            } else {
                cleaned.append(" ")
            }
        }
        return cleaned.split(separator: " ").map(String.init)
    }

    static func expand(_ tokens: [String]) -> Set<String> {
        var expanded = Set(tokens)
        for token in tokens {
            if let related = synonyms[token] {
                expanded.formUnion(related)
            }
        }
        return expanded
    }

    /// Date is checked first: "when", "last [time]" etc. are unambiguous asks for a
    /// date, and should win even when the matched line also happens to contain a price.
    static func expectedCategory(for hints: Set<String>) -> ValueCategory {
        if !hints.isDisjoint(with: dateHints) { return .date }
        if !hints.isDisjoint(with: phoneHints) { return .phone }
        if !hints.isDisjoint(with: percentHints) { return .percent }
        if !hints.isDisjoint(with: moneyHints) { return .money }
        return .generic
    }

    static func regexPatterns(for category: ValueCategory) -> [String] {
        switch category {
        case .date: return datePatterns
        case .phone: return phonePatterns
        case .percent: return percentPatterns
        case .money: return moneyPatterns
        case .generic: return []
        }
    }

    static func firstMatch(of patterns: [String], in line: String) -> String? {
        for pattern in patterns {
            if let range = line.range(of: pattern, options: [.regularExpression, .caseInsensitive]) {
                return String(line[range])
            }
        }
        return nil
    }

    static func topMatchingNotes(for question: String, in notes: [Note], limit: Int = 3) -> [Note] {
        let rawTokens = tokenize(question)
        let questionTokens = rawTokens.filter { !stopWords.contains($0) }
        guard !questionTokens.isEmpty else { return [] }
        let expandedQuestionTokens = expand(questionTokens)

        let scored: [(Note, Double)] = notes.compactMap { note in
            let noteTokens = tokenize(note.title + " " + note.body)
            guard !noteTokens.isEmpty else { return nil }
            let overlap = expandedQuestionTokens.intersection(Set(noteTokens)).count
            guard overlap > 0 else { return nil }
            return (note, Double(overlap) / Double(noteTokens.count).squareRoot())
        }
        return scored.sorted { $0.1 > $1.1 }.prefix(limit).map { $0.0 }
    }

    /// Finds which existing note an AI command like "update the X note" or "delete X" is referring to.
    static func bestMatchingNote(for target: String, in notes: [Note]) -> Note? {
        let trimmedTarget = target.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmedTarget.isEmpty else { return nil }

        if let exact = notes.first(where: { $0.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == trimmedTarget }) {
            return exact
        }
        if let contains = notes.first(where: {
            !$0.title.isEmpty && ($0.title.lowercased().contains(trimmedTarget) || trimmedTarget.contains($0.title.lowercased()))
        }) {
            return contains
        }
        return topMatchingNotes(for: target, in: notes, limit: 1).first
    }

    static func answer(for question: String, in notes: [Note]) -> AnswerResult? {
        let rawTokens = tokenize(question)
        let questionTokens = rawTokens.filter { !stopWords.contains($0) }
        guard !questionTokens.isEmpty else { return nil }
        let expandedQuestionTokens = expand(questionTokens)
        let category = expectedCategory(for: expandedQuestionTokens)

        // Pick the best matching note, normalized by note length so a short, focused
        // note isn't drowned out by a long note that merely shares a few words.
        var bestNote: Note? = nil
        var bestNoteScore = 0.0

        for note in notes {
            let noteTokens = tokenize(note.title + " " + note.body)
            guard !noteTokens.isEmpty else { continue }
            let noteTokenSet = Set(noteTokens)
            let overlap = expandedQuestionTokens.intersection(noteTokenSet).count
            guard overlap > 0 else { continue }
            let normalized = Double(overlap) / Double(noteTokens.count).squareRoot()
            if normalized > bestNoteScore {
                bestNoteScore = normalized
                bestNote = note
            }
        }

        guard let matchedNote = bestNote else { return nil }

        let lines = matchedNote.body
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map(String.init)
        let candidateLines = lines.isEmpty ? [matchedNote.body] : lines

        // Score each line by keyword overlap, with a strong boost for a line that
        // actually contains the kind of value being asked about — so "when did I go"
        // picks the line with a date on it even if a different line mentions the
        // restaurant more times, and even if that same line also has a price on it.
        var bestLine = candidateLines[0]
        var bestLineScore = -1.0
        for line in candidateLines {
            let lineTokens = Set(tokenize(line))
            var score = Double(expandedQuestionTokens.intersection(lineTokens).count)
            if category != .generic, firstMatch(of: regexPatterns(for: category), in: line) != nil {
                score += 1.0
            }
            if score > bestLineScore {
                bestLineScore = score
                bestLine = line
            }
        }

        let extracted = extractAnswerValue(from: bestLine, category: category, hints: expandedQuestionTokens)

        let title = matchedNote.title.isEmpty ? "Untitled" : matchedNote.title
        let sentence = "From the \"\(title)\" note: \(extracted)"

        return AnswerResult(
            matchedNote: matchedNote,
            matchedLine: bestLine,
            extractedAnswer: extracted,
            sentence: sentence
        )
    }

    /// Picks the value out of the matched line. If the question clearly signals a
    /// specific kind of value (a date, a phone number, a price, a percentage), that
    /// exact pattern is searched for directly, wherever it sits in the line — this is
    /// what makes "when did I go" return the date even when a price sits right next to
    /// it. Only when the question doesn't signal a specific type do we fall back to
    /// reading whatever follows a "label = value" style delimiter, and finally to any
    /// number-shaped token in the line as a last resort.
    static func extractAnswerValue(from line: String, category: ValueCategory, hints: Set<String>) -> String {
        if category != .generic, let typed = firstMatch(of: regexPatterns(for: category), in: line) {
            return typed
        }
        if let structured = extractStructuredValue(from: line, hints: hints) {
            return structured
        }
        let fallbackPatterns = datePatterns + moneyPatterns + percentPatterns + phonePatterns + numberPatterns
        if let anyValue = firstMatch(of: fallbackPatterns, in: line) {
            return anyValue
        }
        return line.trimmingCharacters(in: .whitespaces)
    }

    /// Parses simple "Label = Value" / "Label: Value" / "Label - Value" notes and
    /// returns the value directly when the label matches what's being asked about.
    /// Used only once a specific value type has already been ruled out, since a plain
    /// label/value split can't tell a date sitting in the label from a price in the
    /// value — that distinction is what regexPatterns(for:) above is for.
    static func extractStructuredValue(from line: String, hints: Set<String>) -> String? {
        let delimiters = ["=", ":", " - ", " – "]
        for delimiter in delimiters {
            guard let range = line.range(of: delimiter) else { continue }
            let label = String(line[line.startIndex..<range.lowerBound])
            let value = String(line[range.upperBound...]).trimmingCharacters(in: .whitespaces)
            guard !value.isEmpty else { continue }
            let labelTokens = Set(tokenize(label))
            guard !labelTokens.isEmpty, !labelTokens.isDisjoint(with: hints) else { continue }
            return value
        }
        return nil
    }
}

// MARK: - Private notes

enum PrivateNotes {
    private static let patterns = [
        #"\b(password|passwd|pwd|passcode|pass|pin|login|log in|username|cvv|iban|otp|secret|recovery code)s?\b"#,
        #"[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}"#,
        "وشەی نهێنی|پاسوۆرد|پاسۆرد|ڕەمز|تێپەڕەوشە|كلمة السر|كلمة المرور|الرمز"
    ]

    static func looksSensitive(_ text: String) -> Bool {
        patterns.contains { text.range(of: $0, options: [.regularExpression, .caseInsensitive]) != nil }
    }
}

struct PrivateNotesView: View {
    @EnvironmentObject var notesStore: NotesStore
    @State private var searchText = ""

    var body: some View {
        let query = searchText.lowercased()
        let visible = notesStore.notes.filter {
            query.isEmpty || $0.title.lowercased().contains(query) || $0.body.lowercased().contains(query)
        }
        let likely = visible.filter { PrivateNotes.looksSensitive("\($0.title)\n\($0.body)\n\($0.categoryEnglish)") }
        let likelyIDs = Set(likely.map { $0.id })
        let others = visible.filter { !likelyIDs.contains($0.id) }

        List {
            Section {
                if !likely.isEmpty {
                    Button("Make all \(likely.count) below Private") {
                        notesStore.setPrivate(likelyIDs, true)
                    }
                }
                ForEach(likely) { row($0) }
            } header: {
                Text("Might contain passwords")
            } footer: {
                Text("This is a simple guess and can miss notes. Check the other notes too.")
            }
            Section("Other notes") {
                ForEach(others) { row($0) }
            }
        }
        .searchable(text: $searchText, prompt: "Search notes")
        .navigationTitle("Private Notes")
    }

    private func row(_ note: Note) -> some View {
        Toggle(isOn: Binding(
            get: { note.isPrivate },
            set: { notesStore.setPrivate([note.id], $0) }
        )) {
            VStack(alignment: .leading) {
                Text(note.title.isEmpty ? "Untitled" : note.title).lineLimit(1)
                Text(note.previewText).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }
}

// MARK: - Notes list

struct NotesListView: View {
    @EnvironmentObject var notesStore: NotesStore
    @EnvironmentObject var settings: SettingsStore
    @State private var path: [NoteDestination] = []
    @State private var searchText = ""
    @State private var didTapAdd = false
    @State private var showingSettings = false
    @State private var categoryFilter: String? = nil
    @State private var tagFilter: Set<Tag> = []
    @State private var deleteIDs: [UUID]? = nil

    struct NoteDestination: Hashable {
        let id: UUID
        var startEditing: Bool = false
    }

    private var sortedNotes: [Note] {
        notesStore.notes.sorted { $0.dateModified > $1.dateModified }
    }

    private var availableCategories: [String] {
        Set(notesStore.notes.map { $0.categoryEnglish }.filter { !$0.isEmpty }).sorted()
    }

    private var filteredNotes: [Note] {
        var base = sortedNotes
        if let categoryFilter, availableCategories.contains(categoryFilter) {
            base = base.filter { $0.categoryEnglish == categoryFilter }
        }
        let activeTags = tagFilter.intersection(Set(notesStore.notes.flatMap { $0.tags }))
        if !activeTags.isEmpty {
            base = base.filter { activeTags.isSubset(of: Set($0.tags)) }
        }
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return base }
        return base.filter {
            $0.title.lowercased().contains(query) || $0.body.lowercased().contains(query)
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack(alignment: .bottomTrailing) {
                VStack(spacing: 0) {
                    if !availableCategories.isEmpty {
                        CategoryChipsRow(categories: availableCategories, selection: $categoryFilter, allLabel: "All Notes")
                    }

                    TagFilterRow(selection: $tagFilter)

                    Group {
                        if sortedNotes.isEmpty {
                            ContentUnavailableView {
                                Label("No Notes Yet", systemImage: "note.text")
                            } description: {
                                Text("Tap the button below to create your first note.")
                            }
                        } else if filteredNotes.isEmpty {
                            ContentUnavailableView.search(text: searchText)
                        } else {
                            List {
                                ForEach(filteredNotes) { note in
                                    NavigationLink(value: NoteDestination(id: note.id)) {
                                        NoteRowView(note: note)
                                    }
                                    .listRowSeparator(.hidden)
                                    .listRowBackground(Color.clear)
                                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                        Button {
                                            delete(note)
                                        } label: {
                                            Label("Delete", systemImage: "trash")
                                        }
                                        .tint(.red)
                                    }
                                }
                            }
                            .listStyle(.plain)
                            .scrollContentBackground(.hidden)
                            .animation(.snappy, value: filteredNotes)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                // Always visible — previously this hid whenever the notes list
                // was empty, even though the empty-state message told people to
                // "tap the button below" to create their first note.
                Button(action: addNewNote) {
                    Image(systemName: "plus")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 60, height: 60)
                        .background(settings.theme.gradient, in: Circle())
                        .shadow(color: settings.theme.endColor.opacity(0.45), radius: 14, x: 0, y: 7)
                }
                .buttonStyle(ScaleButtonStyle())
                .padding(.trailing, 20)
                .padding(.bottom, 20)
                .sensoryFeedback(.impact(weight: .medium), trigger: didTapAdd)
            }
            .background(AmbientBackground())
            .deleteNeedsPassword($deleteIDs)
            .navigationTitle("Notes")
            .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search notes")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        showingSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(width: 32, height: 32)
                            .background(settings.theme.gradient, in: Circle())
                    }
                }
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView()
            }
            .navigationDestination(for: NoteDestination.self) { dest in
                NoteDetailView(noteID: dest.id, startInEditMode: dest.startEditing)
            }
        }
    }

    private func addNewNote() {
        didTapAdd.toggle()
        let newNote = Note(title: "", body: "")
        notesStore.add(newNote)
        path.append(NoteDestination(id: newNote.id, startEditing: true))
    }

    private func delete(_ note: Note) {
        deleteIDs = [note.id]
    }
}

struct NoteRowView: View {
    @EnvironmentObject var settings: SettingsStore
    let note: Note

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Text(note.title.isEmpty ? "Untitled" : note.title)
                    .font(.title3.weight(.semibold))
                    .fontDesign(.serif)
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Spacer(minLength: 0)

                if note.isPrivate {
                    Image(systemName: "lock.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }

                if note.reminderDate != nil {
                    Image(systemName: note.isReminderCompleted ? "checkmark.circle.fill" : "bell.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(note.isReminderCompleted ? Color.secondary : settings.theme.endColor)
                }
            }

            Text(note.previewText)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2)

            if !note.tags.isEmpty {
                TagChips(tags: note.tags)
            }

            HStack(spacing: 8) {
                if !note.categoryEnglish.isEmpty {
                    Text(note.categoryKurdish.isEmpty ? note.categoryEnglish : "\(note.categoryEnglish) · \(note.categoryKurdish)")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(settings.theme.endColor.opacity(0.14), in: Capsule())
                        .foregroundStyle(settings.theme.endColor)
                }

                Spacer(minLength: 0)

                Text(relativeDateFormatter.localizedString(for: note.dateModified, relativeTo: Date()))
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(16)
        .padding(.leading, 4)
        .cardBackground()
        .modifier(Spine(muted: note.isPrivate))
        .shadow(color: settings.theme.startColor.opacity(0.10), radius: 10, x: 0, y: 5)
    }
}

// MARK: - Note detail / editor

struct NoteDetailView: View {
    @EnvironmentObject var notesStore: NotesStore
    @EnvironmentObject var settings: SettingsStore
    let noteID: UUID
    var highlightText: String? = nil
    var highlightColor: Color = Color(red: 1.0, green: 0.8, blue: 0.2)
    var startInEditMode: Bool = false

    // Needed so other files can open a note.
    init(noteID: UUID, highlightText: String? = nil,
         highlightColor: Color = Color(red: 1.0, green: 0.8, blue: 0.2), startInEditMode: Bool = false) {
        self.noteID = noteID
        self.highlightText = highlightText
        self.highlightColor = highlightColor
        self.startInEditMode = startInEditMode
    }

    @State private var isEditing = false
    @State private var draftTitle = ""
    @State private var draftBody = ""
    @State private var didSave = false
    @State private var autoCategorizeTask: Task<Void, Never>? = nil
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case title, body
    }

    private var note: Note? {
        notesStore.notes.first(where: { $0.id == noteID })
    }

    var body: some View {
        Group {
            if let note {
                Group {
                    if isEditing {
                        editingView
                    } else {
                        readingView(note: note)
                    }
                }
                .background(AmbientBackground())
                .navigationTitle(isEditing ? "Edit Note" : "")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button {
                            handleToolbarTap(note: note)
                        } label: {
                            Text(isEditing ? "Save" : "Edit")
                                .fontWeight(.semibold)
                        }
                    }
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer()
                        Button("Done") { focusedField = nil }
                            .fontWeight(.semibold)
                    }
                }
                .sensoryFeedback(.success, trigger: didSave)
                .onAppear {
                    guard startInEditMode, !isEditing else { return }
                    draftTitle = note.title
                    draftBody = note.body
                    isEditing = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                        focusedField = .title
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
                    // Save typed text before the app locks itself.
                    if isEditing, let current = notesStore.notes.first(where: { $0.id == noteID }),
                       draftTitle != current.title || draftBody != current.body {
                        saveDraft(originalNote: current)
                    }
                }
                .onDisappear {
                    // Leaving without "Save" keeps the text. An empty brand-new note is discarded.
                    guard isEditing, let current = notesStore.notes.first(where: { $0.id == noteID }) else { return }
                    let empty = (draftTitle + draftBody).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    if empty && startInEditMode && current.title.isEmpty && current.body.isEmpty {
                        notesStore.delete(ids: [noteID])
                    } else if draftTitle != current.title || draftBody != current.body {
                        saveDraft(originalNote: current)
                    }
                }
            } else {
                ContentUnavailableView("Note Not Found", systemImage: "exclamationmark.triangle")
            }
        }
    }

    @ViewBuilder
    private var privateSwitch: some View {
        if let note {
            Toggle(isOn: Binding(
                get: { note.isPrivate },
                set: { notesStore.setPrivate([note.id], $0) }
            )) {
                Label("Private (never sent to AI)", systemImage: note.isPrivate ? "lock.fill" : "lock.open")
                    .font(.subheadline.weight(.semibold))
            }
            .tint(settings.theme.endColor)

            Picker(selection: Binding(
                get: { note.folderName },
                set: { notesStore.setFolder(note.id, $0) }
            )) {
                Text("No folder").tag("")
                ForEach(FolderStore.shared.all(notesStore.notes)) { Text($0.name).tag($0.name) }
            } label: {
                Label("Folder", systemImage: "folder")
            }
            .pickerStyle(.menu)

            NoteTagsBar(noteID: note.id)
        }
    }

    private var editingView: some View {
        VStack(alignment: .leading, spacing: 14) {
            TextField("Title", text: $draftTitle)
                .font(.system(.title2, design: .rounded, weight: .bold))
                .focused($focusedField, equals: .title)
                .submitLabel(.next)
                .onSubmit { focusedField = .body }
                .padding(.horizontal, 20)
                .padding(.top, 16)

            // A soft fading gradient instead of a hard system Divider — feels less
            // like a form field and more like part of the note.
            LinearGradient(
                colors: [settings.theme.endColor.opacity(0.4), settings.theme.startColor.opacity(0.05)],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(height: 2)
            .clipShape(Capsule())
            .padding(.horizontal, 20)

            privateSwitch
                .padding(.horizontal, 20)

            ZStack(alignment: .topLeading) {
                if draftBody.isEmpty {
                    Text("Start writing…")
                        .foregroundStyle(.tertiary)
                        .padding(.top, 8)
                        .padding(.leading, 5)
                        .allowsHitTesting(false)
                }
                TextEditor(text: $draftBody)
                    .focused($focusedField, equals: .body)
                    .scrollContentBackground(.hidden)
            }
            .font(.body)
            .padding(.horizontal, 15)
            .frame(maxHeight: .infinity)
        }
        .onChange(of: draftTitle) { _, _ in scheduleAutoCategorize() }
        .onChange(of: draftBody) { _, _ in scheduleAutoCategorize() }
    }

    private func readingView(note: Note) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(note.title.isEmpty ? "Untitled" : note.title)
                        .font(.system(.largeTitle, design: .serif, weight: .bold))
                        .fixedSize(horizontal: false, vertical: true)

                    if !note.categoryEnglish.isEmpty {
                        Text(note.categoryKurdish.isEmpty ? note.categoryEnglish : "\(note.categoryEnglish) · \(note.categoryKurdish)")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(settings.theme.endColor.opacity(0.14), in: Capsule())
                            .foregroundStyle(settings.theme.endColor)
                    }
                }

                privateSwitch

                MaterialNoteText(noteID: note.id, highlight: highlightText, highlightColor: highlightColor)
                    .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 6) {
                    Label("Created \(absoluteDateFormatter.string(from: note.dateCreated))", systemImage: "calendar")
                    Label("Edited \(relativeDateFormatter.localizedString(for: note.dateModified, relativeTo: Date()))", systemImage: "clock")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardBackground(cornerRadius: 16)
                .padding(.top, 8)
            }
            .padding(20)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private func handleToolbarTap(note: Note) {
        if isEditing {
            saveDraft(originalNote: note)
            focusedField = nil
            didSave.toggle()
        } else {
            draftTitle = note.title
            draftBody = note.body
            focusedField = .title
        }
        withAnimation(.snappy) { isEditing.toggle() }
    }

    private func saveDraft(originalNote: Note) {
        var updated = originalNote
        updated.title = draftTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Untitled"
            : draftTitle
        updated.body = draftBody
        updated.dateModified = Date()
        notesStore.update(updated)
    }

    /// While the user writes a note themselves, wait for a pause in typing, then have the
    /// online AI suggest a bilingual category — but only if one isn't already set, and only
    /// when online AI is actually configured. Never touches the offline model.
    private func scheduleAutoCategorize() {
        guard settings.useOnlineAI, !settings.deepSeekAPIKey.isEmpty else { return }
        autoCategorizeTask?.cancel()

        let titleSnapshot = draftTitle
        let bodySnapshot = draftBody
        let targetID = noteID

        autoCategorizeTask = Task {
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            guard !Task.isCancelled else { return }
            guard let current = notesStore.notes.first(where: { $0.id == targetID }), current.categoryEnglish.isEmpty else { return }
            guard !current.isPrivate, !PrivateNotes.looksSensitive(titleSnapshot + "\n" + bodySnapshot) else { return }

            guard let result = await OnlineAI.suggestCategory(title: titleSnapshot, body: bodySnapshot, apiKey: settings.deepSeekAPIKey) else { return }
            guard !Task.isCancelled else { return }

            // Re-fetch the latest note rather than reusing `current` — avoids clobbering
            // a category the user or another action may have set in the meantime.
            guard var latest = notesStore.notes.first(where: { $0.id == targetID }), latest.categoryEnglish.isEmpty, !latest.isPrivate else { return }
            latest.categoryEnglish = result.en
            latest.categoryKurdish = result.ku
            notesStore.update(latest)
        }
    }

    private func highlightedAttributedString(body: String, highlight: String?, color: Color) -> AttributedString {
        guard let highlight, !highlight.isEmpty,
              let stringRange = body.range(of: highlight, options: [.caseInsensitive]) else {
            return AttributedString(body)
        }

        let prefix = String(body[body.startIndex..<stringRange.lowerBound])
        let match = String(body[stringRange])
        let suffix = String(body[stringRange.upperBound...])

        var matchAttr = AttributedString(match)
        matchAttr.backgroundColor = color.opacity(0.45)
        matchAttr.foregroundColor = Color.primary

        return AttributedString(prefix) + matchAttr + AttributedString(suffix)
    }
}

// MARK: - Ask tab (chat-style)

enum PendingUndoAction: Equatable {
    case restoreNote(Note)
    case removeNote(UUID)
}

/// A tappable chip for a note the AI drew its answer from, colored with a randomly assigned theme.
struct SourceNoteChip: Identifiable, Equatable {
    let id: UUID // the note's own id
    let title: String
    let theme: AppTheme
}

/// One piece of an AI answer, optionally tied to a source note (and colored to match its chip).
struct ResolvedAnswerSegment: Identifiable, Equatable {
    let id = UUID()
    var text: String
    var noteID: UUID?
    var excerpt: String?
    var theme: AppTheme?
    var isValue: Bool = false
}

struct ChatMessage: Identifiable, Equatable {
    enum Kind: Equatable {
        case userQuestion(String)
        case answerCard(AnswerResult)
        case plainText(String)
        case actionResult(text: String, undo: PendingUndoAction?)
        case confirmDelete(note: Note)
        case sourcedAnswer(chips: [SourceNoteChip], segments: [ResolvedAnswerSegment])
    }

    var id: UUID = UUID()
    let kind: Kind
}

private struct ChatBubbleUser: View {
    @EnvironmentObject var settings: SettingsStore
    let text: String

    var body: some View {
        HStack {
            Spacer(minLength: 48)
            Text(text)
                .font(.body)
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .background {
                    UnevenRoundedRectangle(
                        cornerRadii: .init(topLeading: 20, bottomLeading: 20, bottomTrailing: 6, topTrailing: 20),
                        style: .continuous
                    )
                    .fill(settings.theme.gradient)
                    .shadow(color: settings.theme.endColor.opacity(0.25), radius: 8, x: 0, y: 4)
                }
                .textSelection(.enabled)
        }
    }
}

private struct ChatBubbleAssistantPlain: View {
    let text: String

    var body: some View {
        HStack {
            Text(text)
                .font(.body)
                .foregroundStyle(.primary)
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .background {
                    UnevenRoundedRectangle(
                        cornerRadii: .init(topLeading: 20, bottomLeading: 6, bottomTrailing: 20, topTrailing: 20),
                        style: .continuous
                    )
                    .fill(Color(.secondarySystemGroupedBackground))
                    .shadow(color: .black.opacity(0.04), radius: 6, x: 0, y: 3)
                }
                .modifier(Spine(radius: 16))
                .textSelection(.enabled)
            Spacer(minLength: 48)
        }
    }
}

/// A clean, themed box for a copyable answer value (password, code, price, etc.) with a tap-to-copy icon.
private struct ValueCopyChip: View {
    let text: String
    let theme: AppTheme
    @State private var didCopy = false

    var body: some View {
        Button {
            UIPasteboard.general.string = text
            withAnimation(.snappy) { didCopy = true }
            Task {
                try? await Task.sleep(nanoseconds: 1_200_000_000)
                withAnimation(.snappy) { didCopy = false }
            }
        } label: {
            HStack(spacing: 8) {
                Text(text)
                    .font(.system(.body, design: .monospaced).weight(.semibold))
                    .foregroundStyle(.white)
                Image(systemName: didCopy ? "checkmark.circle.fill" : "doc.on.doc")
                    .font(.subheadline)
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(theme.gradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .shadow(color: theme.endColor.opacity(0.35), radius: 8, x: 0, y: 4)
        }
        .buttonStyle(.plain)
    }
}

struct AskView: View {
    @EnvironmentObject var notesStore: NotesStore
    @EnvironmentObject var settings: SettingsStore

    @State private var questionText = ""
    @State private var messages: [ChatMessage] = []
    @State private var path: [AskDestination] = []
    @State private var didAsk = false
    @State private var conversationHistory: [ConversationTurn] = []
    @State private var historyPrivateIDs: Set<UUID> = []
    @State private var followUps: [String] = []
    @State private var deleteIDs: [UUID]? = nil
    @State private var deleteMessageID: UUID? = nil
    @State private var deleteTitle = ""
    @AppStorage("sahand_info_think_harder") private var thinkHarder = false
    @AppStorage("sahand_info_ask_folder") private var askFolder = ""
    @FocusState private var isInputFocused: Bool

    private let suggestions = [
        "How much did the restaurant cost?",
        "Find a password in my notes",
        "Create a new note for me"
    ]

    struct AskDestination: Hashable {
        let noteID: UUID
        let highlight: String?
        var highlightColor: Color? = nil
    }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                Group {
                    if messages.isEmpty {
                        emptyState
                    } else {
                        chatScrollView
                    }
                }
                // Tapping any empty space above the input bar dismisses the keyboard.
                // simultaneousGesture (rather than onTapGesture) so buttons inside —
                // the note chip, the trash icon — still register their own taps too.
                .contentShape(Rectangle())
                .simultaneousGesture(TapGesture().onEnded { dismissKeyboard() })

                followUpRow
                inputBar
            }
            .background(AmbientBackground())
            .deleteNeedsPassword($deleteIDs) { finishDelete() }
            .navigationTitle("Ask")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: AskDestination.self) { dest in
                NoteDetailView(noteID: dest.noteID, highlightText: dest.highlight, highlightColor: dest.highlightColor ?? Color(red: 1.0, green: 0.8, blue: 0.2))
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Toggle(isOn: $thinkHarder) {
                        Label("Think harder", systemImage: "brain")
                            .labelStyle(.titleAndIcon)
                    }
                    .toggleStyle(.button)
                }
                ToolbarItem(placement: .navigationBarLeading) {
                    Menu {
                        Picker("Scan", selection: $askFolder) {
                            Text("All notes").tag("")
                            ForEach(FolderStore.shared.all(notesStore.notes)) { Text($0.name).tag($0.name) }
                        }
                    } label: {
                        Label(FolderStore.shared.all(notesStore.notes).contains { $0.name == askFolder } ? askFolder : "All notes", systemImage: "folder")
                            .labelStyle(.titleAndIcon)
                    }
                }
                if !messages.isEmpty {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button(role: .destructive) {
                            withAnimation(.snappy) { messages.removeAll() }
                            conversationHistory.removeAll()
                            followUps = []
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.title3)
                                .symbolRenderingMode(.hierarchical)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .sensoryFeedback(.selection, trigger: didAsk)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "sparkles")
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 76, height: 76)
                .background(settings.theme.gradient, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .shadow(color: settings.theme.endColor.opacity(0.4), radius: 18, x: 0, y: 10)

            Text("Ask your notes")
                .font(.system(.title2, design: .rounded, weight: .bold))
            Text("Get quick answers pulled straight from what you've written.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)

            VStack(spacing: 8) {
                ForEach(suggestions, id: \.self) { suggestion in
                    Button {
                        questionText = suggestion
                        isInputFocused = true
                    } label: {
                        Text(suggestion)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                            .background(Color(.secondarySystemGroupedBackground), in: Capsule())
                            .overlay(Capsule().strokeBorder(Color.primary.opacity(0.06), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, 6)

            Spacer()
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var chatScrollView: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    ForEach(messages) { message in
                        messageView(for: message)
                            .id(message.id)
                    }
                }
                .padding(16)
            }
            .onChange(of: messages.count) { _, _ in
                guard let lastID = messages.last?.id else { return }
                withAnimation(.snappy) {
                    proxy.scrollTo(lastID, anchor: .bottom)
                }
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    @ViewBuilder
    private func messageView(for message: ChatMessage) -> some View {
        switch message.kind {
        case .userQuestion(let text):
            ChatBubbleUser(text: text)
        case .answerCard(let result):
            HStack(alignment: .top, spacing: 0) {
                AnswerCardView(result: result) {
                    path.append(AskDestination(noteID: result.matchedNote.id, highlight: result.extractedAnswer))
                }
                .frame(maxWidth: 320, alignment: .leading)
                Spacer(minLength: 24)
            }
        case .plainText(let text):
            if text == "Thinking…" {
                TypingIndicator()
            } else {
                ChatBubbleAssistantPlain(text: text)
            }
        case .actionResult(let text, let undo):
            VStack(alignment: .leading, spacing: 6) {
                ChatBubbleAssistantPlain(text: text)
                if let undo {
                    HStack {
                        Button {
                            performUndo(undo)
                        } label: {
                            Label("Undo", systemImage: "arrow.uturn.backward")
                                .font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        Spacer(minLength: 40)
                    }
                }
            }
        case .confirmDelete(let note):
            VStack(alignment: .leading, spacing: 8) {
                ChatBubbleAssistantPlain(text: "Delete \"\(note.title.isEmpty ? "Untitled" : note.title)\"? This can't be undone.")
                HStack(spacing: 10) {
                    Button(role: .destructive) {
                        confirmPendingDelete(note: note, messageID: message.id)
                    } label: {
                        Text("Delete")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .controlSize(.small)

                    Button {
                        cancelPendingDelete(messageID: message.id)
                    } label: {
                        Text("Keep it")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Spacer(minLength: 24)
                }
            }
        case .sourcedAnswer(let chips, let segments):
            VStack(alignment: .leading, spacing: 10) {
                if !chips.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(chips) { chip in
                                Button {
                                    openSourceNote(chip: chip, segments: segments)
                                } label: {
                                    Text(chip.title)
                                        .font(.caption.weight(.semibold))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(chip.theme.gradient, in: Capsule())
                                        .foregroundStyle(.white)
                                        .shadow(color: chip.theme.endColor.opacity(0.35), radius: 6, x: 0, y: 3)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.leading, 16)
                    }
                }

                HStack {
                    sourcedAnswerText(segments: segments)
                        .font(.body)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 11)
                        .background {
                            UnevenRoundedRectangle(
                                cornerRadii: .init(topLeading: 20, bottomLeading: 6, bottomTrailing: 20, topTrailing: 20),
                                style: .continuous
                            )
                            .fill(Color(.secondarySystemGroupedBackground))
                            .shadow(color: .black.opacity(0.04), radius: 6, x: 0, y: 3)
                        }
                        .textSelection(.enabled)
                    Spacer(minLength: 24)
                }

                let valueSegments = segments.filter { $0.isValue }
                if !valueSegments.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(valueSegments) { segment in
                            ValueCopyChip(text: segment.text, theme: segment.theme ?? settings.theme)
                        }
                    }
                    .padding(.leading, 16)
                }
            }
        }
    }

    private func sourcedAnswerText(segments: [ResolvedAnswerSegment]) -> Text {
        var result = AttributedString("")
        for segment in segments {
            var attr = AttributedString(segment.text)
            if let theme = segment.theme {
                attr.backgroundColor = theme.startColor.opacity(0.35)
                attr.foregroundColor = Color.primary
            }
            result += attr
        }
        return Text(result)
    }

    private func openSourceNote(chip: SourceNoteChip, segments: [ResolvedAnswerSegment]) {
        let excerpt = segments.first(where: { $0.noteID == chip.id })?.excerpt
        path.append(AskDestination(noteID: chip.id, highlight: excerpt, highlightColor: chip.theme.startColor))
    }

    private func performUndo(_ undo: PendingUndoAction) {
        switch undo {
        case .restoreNote(let note):
            var restored = note
            if let now = notesStore.notes.first(where: { $0.id == note.id }) {
                restored.isPrivate = restored.isPrivate || now.isPrivate
                restored.folderName = now.folderName
                restored.tags = now.tags
                restored.materials = now.materials
                restored.reminders = now.reminders
            }
            notesStore.update(restored)
        case .removeNote(let id):
            deleteMessageID = nil
            deleteIDs = [id]
        }
    }

    private func confirmPendingDelete(note: Note, messageID: UUID) {
        deleteTitle = note.title.isEmpty ? "Untitled" : note.title
        deleteMessageID = messageID
        deleteIDs = [note.id]
    }

    private func cancelPendingDelete(messageID: UUID) {
        if let index = messages.firstIndex(where: { $0.id == messageID }) {
            withAnimation(.snappy) {
                messages[index] = ChatMessage(id: messageID, kind: .plainText("Okay, kept it."))
            }
        }
    }

    @ViewBuilder
    private var followUpRow: some View {
        if !followUps.isEmpty && !messages.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(followUps, id: \.self) { text in
                        Button {
                            questionText = text
                            sendQuestion()
                        } label: {
                            Label(text, systemImage: "arrow.turn.down.right")
                                .font(.subheadline.weight(.medium))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .background(settings.theme.endColor.opacity(0.14), in: Capsule())
                                .foregroundStyle(Color.primary)
                        }
                        .buttonStyle(ScaleButtonStyle())
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
        }
    }

    private func finishDelete() {
        guard let id = deleteMessageID, let index = messages.firstIndex(where: { $0.id == id }) else { return }
        withAnimation(.snappy) {
            messages[index] = ChatMessage(id: id, kind: .plainText("Deleted \"\(deleteTitle)\"."))
        }
    }

    private var inputBar: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField("Ask something…", text: $questionText, axis: .vertical)
                .lineLimit(1...4)
                .focused($isInputFocused)
                .submitLabel(.send)
                .onSubmit(sendQuestion)
                .padding(.horizontal, 18)
                .padding(.vertical, 11)
                .background(Color(.secondarySystemGroupedBackground), in: Capsule())
                .overlay {
                    Capsule()
                        .strokeBorder(settings.theme.gradient, lineWidth: 1.5)
                        .opacity(isInputFocused ? 1 : 0)
                        .animation(.snappy, value: isInputFocused)
                }

            Button(action: sendQuestion) {
                Image(systemName: "arrow.up")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(settings.theme.gradient, in: Circle())
                    .shadow(color: settings.theme.endColor.opacity(0.4), radius: 8, x: 0, y: 4)
            }
            .buttonStyle(ScaleButtonStyle())
            .disabled(questionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .opacity(questionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.4 : 1)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }

    /// Resigns the on-screen keyboard. Clears the FocusState binding and also
    /// forces first-responder resignation as a safety net, since a vertical-axis
    /// TextField can occasionally ignore the FocusState change on its own.
    private func dismissKeyboard() {
        isInputFocused = false
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private func sendQuestion() {
        let trimmed = questionText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        // The local model can only answer one question at a time.
        guard !messages.contains(where: { $0.kind == .plainText("Thinking…") }) else { return }
        dismissKeyboard()
        didAsk.toggle()
        questionText = ""
        followUps = []

        withAnimation(.snappy) {
            messages.append(ChatMessage(kind: .userQuestion(trimmed)))
        }

        switch settings.answerMode {
        case .jumpAndHighlight:
            if let result = QuestionAnswerer.answer(for: trimmed, in: notesStore.notes) {
                let noteTitle = result.matchedNote.title.isEmpty ? "Untitled" : result.matchedNote.title
                withAnimation(.snappy) {
                    messages.append(ChatMessage(kind: .plainText("Found it in \"\(noteTitle)\" — opening now.")))
                }
                path.append(AskDestination(noteID: result.matchedNote.id, highlight: result.extractedAnswer))
            } else {
                withAnimation(.snappy) {
                    messages.append(ChatMessage(kind: .plainText("I couldn't find an answer to that in your notes. Try different words or add more detail.")))
                }
            }

        case .aiAnswer:
            // Forget the chat memory if the Private switches changed, so nothing
            // answered earlier about a now-private note is sent again.
            let privateNotes = notesStore.notes.filter { $0.isPrivate }
            let privateIDs = Set(privateNotes.map { $0.id })
            if privateIDs != historyPrivateIDs {
                conversationHistory.removeAll()
                historyPrivateIDs = privateIDs
            }
            let aiNotes = notesStore.notes.filter { !$0.isPrivate }

            // Private notes are searched by keyword on the device and only shown to you.
            let privateMatches = Array(KeywordIndex.search(KeywordIndex.terms(from: trimmed), in: privateNotes).prefix(5))
            if !privateMatches.isEmpty {
                let chips = privateMatches.map {
                    SourceNoteChip(id: $0.id, title: $0.title.isEmpty ? "Untitled" : $0.title, theme: settings.theme)
                }
                let info = ResolvedAnswerSegment(text: "These private notes match. Tap a name above to open it. The AI did not see them.", noteID: nil, excerpt: nil, theme: nil, isValue: false)
                messages.append(ChatMessage(kind: .sourcedAnswer(chips: chips, segments: [info])))
            }

            let thinkingID = UUID()
            withAnimation(.snappy) {
                messages.append(ChatMessage(id: thinkingID, kind: .plainText("Thinking…")))
            }
            let searchSeed = (conversationHistory.suffix(2).map { $0.text } + [trimmed]).joined(separator: " ")
            let topMatchedNotes = Array(KeywordIndex.search(KeywordIndex.terms(from: searchSeed), in: aiNotes).prefix(3))
            let historySnapshot = conversationHistory
            let previous = historySnapshot.last(where: { $0.role == "user" })?.text ?? ""
            Task {
                if !settings.useOnlineAI {
                    let outcome = await Assistant.handle(trimmed, history: historySnapshot, store: notesStore, settings: settings)
                    let kind: ChatMessage.Kind
                    var remember = "Done."
                    var next: [String] = []
                    switch outcome {
                    case .answer(let found):
                        kind = foundKind(found)
                        let titles = notesStore.notes.filter { found.noteIDs.contains($0.id) }.prefix(3).map { $0.title }
                        remember = found.text + (titles.isEmpty ? "" : " (note: \(titles.joined(separator: ", ")))")
                        next = titles.isEmpty
                            ? ["Explain more", "Give an example", "Make it shorter"]
                            : ["What else do my notes say about it?", "When was that, in my notes?", "Open that note"]
                    case .done(let text, let undo):
                        kind = .actionResult(text: text, undo: undo)
                        if !text.hasSuffix("is now Private.") {
                            remember = text
                            next = ["Open that note", "Remind me about it tomorrow at 9am"]
                        }
                    case .confirmDelete(let note):
                        kind = .confirmDelete(note: note)
                    case .open(let note, let text):
                        kind = .plainText(text)
                        if !note.isPrivate { remember = text }
                        path.append(AskDestination(noteID: note.id, highlight: nil))
                    }
                    conversationHistory.append(ConversationTurn(role: "user", text: trimmed))
                    conversationHistory.append(ConversationTurn(role: "model", text: remember))
                    conversationHistory = Array(conversationHistory.suffix(20))
                    followUps = next
                    if let index = messages.firstIndex(where: { $0.id == thinkingID }) {
                        withAnimation(.snappy) {
                            messages[index] = ChatMessage(id: thinkingID, kind: kind)
                        }
                    }
                    return
                }

                let rawText = settings.useOnlineAI
                    ? await OnlineAI.answer(question: trimmed, relevantNotes: aiNotes, apiKey: settings.deepSeekAPIKey, history: historySnapshot, notePattern: settings.notePattern)
                    : await LocalAI.shared.answer(question: trimmed, relevantNotes: topMatchedNotes)

                let parsed = AIProtocol.parse(rawText)
                var replyText = parsed.reply
                var pendingUndo: PendingUndoAction? = nil
                var pendingDelete: Note? = nil
                var sourcedKind: ChatMessage.Kind? = nil

                switch parsed.action {
                case "create_note":
                    let title = (parsed.title?.isEmpty == false) ? parsed.title! : "Untitled"
                    var newNote = Note(title: title, body: parsed.content ?? "")
                    newNote.categoryEnglish = parsed.categoryEnglish ?? ""
                    newNote.categoryKurdish = parsed.categoryKurdish ?? ""
                    if let dateString = parsed.reminderDate {
                        if let parsedDate = AIProtocol.reminderDateFormatter.date(from: dateString) {
                            newNote.reminderDate = parsedDate
                        } else {
                            replyText += " (I couldn't understand the reminder time, so no reminder was set — try rephrasing it.)"
                        }
                    }
                    notesStore.add(newNote)
                    pendingUndo = .removeNote(newNote.id)

                case "update_note":
                    if let targetText = parsed.target,
                       let match = QuestionAnswerer.bestMatchingNote(for: targetText, in: notesStore.notes.filter { !$0.isPrivate }) {
                        let original = match
                        var updated = match
                        updated.body = parsed.content ?? match.body
                        if let newTitle = parsed.title, !newTitle.isEmpty { updated.title = newTitle }
                        if let categoryEnglish = parsed.categoryEnglish { updated.categoryEnglish = categoryEnglish }
                        if let categoryKurdish = parsed.categoryKurdish { updated.categoryKurdish = categoryKurdish }
                        updated.dateModified = Date()
                        notesStore.update(updated)
                        pendingUndo = .restoreNote(original)
                    } else {
                        replyText = "I couldn't figure out which note to update. Try naming it more specifically."
                    }

                case "delete_note":
                    if let targetText = parsed.target,
                       let match = QuestionAnswerer.bestMatchingNote(for: targetText, in: notesStore.notes.filter { !$0.isPrivate }) {
                        pendingDelete = match
                    } else {
                        replyText = "I couldn't figure out which note to delete. Try naming it more specifically."
                    }

                case "set_reminder":
                    if let targetText = parsed.target,
                       let match = QuestionAnswerer.bestMatchingNote(for: targetText, in: notesStore.notes.filter { !$0.isPrivate }) {
                        let original = match
                        var updated = match
                        if let dateString = parsed.reminderDate {
                            if let parsedDate = AIProtocol.reminderDateFormatter.date(from: dateString) {
                                updated.reminderDate = parsedDate
                            } else {
                                replyText += " (I couldn't understand the reminder time, so the date wasn't changed — try rephrasing it.)"
                            }
                        }
                        if let done = parsed.reminderDone {
                            updated.isReminderCompleted = done
                        }
                        updated.dateModified = Date()
                        notesStore.update(updated)
                        pendingUndo = .restoreNote(original)
                    } else {
                        replyText = "I couldn't figure out which note to set a reminder on. Try naming it more specifically."
                    }

                case "set_category":
                    if let targetText = parsed.target,
                       let match = QuestionAnswerer.bestMatchingNote(for: targetText, in: notesStore.notes.filter { !$0.isPrivate }) {
                        let original = match
                        var updated = match
                        if let categoryEnglish = parsed.categoryEnglish { updated.categoryEnglish = categoryEnglish }
                        if let categoryKurdish = parsed.categoryKurdish { updated.categoryKurdish = categoryKurdish }
                        updated.dateModified = Date()
                        notesStore.update(updated)
                        pendingUndo = .restoreNote(original)
                    } else {
                        replyText = "I couldn't figure out which note to categorize. Try naming it more specifically."
                    }

                default:
                    sourcedKind = buildSourcedAnswerKind(parsed: parsed, replyText: replyText)
                }

                conversationHistory.append(ConversationTurn(role: "user", text: trimmed))
                conversationHistory.append(ConversationTurn(role: "model", text: replyText))
                if conversationHistory.count > 20 {
                    conversationHistory = Array(conversationHistory.suffix(20))
                }

                if let index = messages.firstIndex(where: { $0.id == thinkingID }) {
                    withAnimation(.snappy) {
                        if let pendingDelete {
                            messages[index] = ChatMessage(id: thinkingID, kind: .confirmDelete(note: pendingDelete))
                        } else if let sourcedKind {
                            messages[index] = ChatMessage(id: thinkingID, kind: sourcedKind)
                        } else {
                            messages[index] = ChatMessage(id: thinkingID, kind: .actionResult(text: replyText, undo: pendingUndo))
                        }
                    }
                }
            }
        }
    }

    /// Shows an offline answer with buttons for the notes it came from.
    private func foundKind(_ found: FoundAnswer) -> ChatMessage.Kind {
        let chips: [SourceNoteChip] = found.noteIDs.compactMap { id in
            guard let note = notesStore.notes.first(where: { $0.id == id }) else { return nil }
            return SourceNoteChip(id: id, title: note.title.isEmpty ? "Untitled" : note.title, theme: settings.theme)
        }
        var segments = [ResolvedAnswerSegment(text: found.text, noteID: nil, excerpt: nil, theme: nil)]
        if !found.value.isEmpty {
            segments.append(ResolvedAnswerSegment(text: "\n", noteID: nil, excerpt: nil, theme: nil))
            segments.append(ResolvedAnswerSegment(text: found.value, noteID: found.noteIDs.first, excerpt: found.value, theme: settings.theme, isValue: true))
        }
        return .sourcedAnswer(chips: chips, segments: segments)
    }

    /// Tries to build a colored, source-attributed answer from the AI's segments.
    /// Falls back to nil (plain text) if the segments don't reconstruct the reply exactly,
    /// or don't resolve to any real notes — so a slip-up from the AI never breaks the answer.
    private func buildSourcedAnswerKind(parsed: AIActionResponse, replyText: String) -> ChatMessage.Kind? {
        guard !parsed.segments.isEmpty else { return nil }

        // Sanity check instead of requiring an exact character match: the model's "reply" and
        // "segments" fields are generated somewhat independently, so tiny punctuation/spacing
        // differences between them are common and shouldn't kill the whole highlight feature.
        // Only bail out if segments look suspiciously incomplete compared to the reply.
        let reconstructedLength = parsed.segments.reduce(0) { $0 + $1.text.count }
        guard Double(reconstructedLength) >= Double(replyText.count) * 0.6 else { return nil }

        var seenTitles: [String] = []
        for segment in parsed.segments {
            if let title = segment.sourceNote, !title.isEmpty, !seenTitles.contains(title) {
                seenTitles.append(title)
            }
        }

        var pool = AppTheme.allCases.filter { $0 != settings.theme }.shuffled()
        if pool.isEmpty { pool = AppTheme.allCases.shuffled() }

        var titleToTheme: [String: AppTheme] = [:]
        var titleToNoteID: [String: UUID] = [:]
        var chips: [SourceNoteChip] = []

        for (index, title) in seenTitles.enumerated() {
            guard let note = QuestionAnswerer.bestMatchingNote(for: title, in: notesStore.notes.filter { !$0.isPrivate }) else { continue }
            let theme = pool[index % pool.count]
            titleToTheme[title] = theme
            titleToNoteID[title] = note.id
            chips.append(SourceNoteChip(id: note.id, title: note.title.isEmpty ? "Untitled" : note.title, theme: theme))
        }

        let resolvedSegments: [ResolvedAnswerSegment] = parsed.segments.compactMap { segment in
            guard !segment.text.isEmpty else { return nil }
            let noteID = segment.sourceNote.flatMap { titleToNoteID[$0] }
            // A copyable value still gets a theme color to render its box, even if it didn't
            // resolve to a real note — falls back to the app's current theme in that case.
            let theme = segment.sourceNote.flatMap { titleToTheme[$0] } ?? (segment.isValue ? settings.theme : nil)
            let showTheme = (noteID != nil || segment.isValue) ? theme : nil
            return ResolvedAnswerSegment(text: segment.text, noteID: noteID, excerpt: segment.sourceExcerpt, theme: showTheme, isValue: segment.isValue)
        }
        guard !resolvedSegments.isEmpty else { return nil }

        // Worth the rich rendering if we resolved at least one source chip, or there's a copyable value.
        guard !chips.isEmpty || resolvedSegments.contains(where: { $0.isValue }) else { return nil }

        return .sourcedAnswer(chips: chips, segments: resolvedSegments)
    }
}

struct AnswerCardView: View {
    @EnvironmentObject var settings: SettingsStore
    let result: AnswerResult
    let onTapNote: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 24, height: 24)
                    .background(settings.theme.gradient, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text("Answer")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            Text(result.sentence)
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)

            Button(action: onTapNote) {
                HStack(spacing: 8) {
                    Image(systemName: "note.text")
                        .foregroundStyle(settings.theme.endColor)
                    Text(result.matchedNote.title.isEmpty ? "Untitled" : result.matchedNote.title)
                        .lineLimit(1)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .cardBackground()
    }
}

// MARK: - Settings tab

struct SettingsView: View {
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var notesStore: NotesStore
    @Environment(\.dismiss) private var dismiss

    @State private var pendingExportURL: URL?
    @State private var showingImporter = false
    @State private var importStatusMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    // Answering style
                    VStack(alignment: .leading, spacing: 12) {
                        sectionHeader("Answering Style", systemImage: "sparkles")

                        ForEach(AnswerMode.allCases) { mode in
                            Button {
                                withAnimation(.snappy) { settings.answerMode = mode }
                            } label: {
                                HStack(alignment: .top, spacing: 14) {
                                    Image(systemName: mode == .aiAnswer ? "sparkles" : "arrow.right.circle.fill")
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .frame(width: 38, height: 38)
                                        .background(settings.theme.gradient, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(mode.displayName)
                                            .font(.headline)
                                            .foregroundStyle(.primary)
                                        Text(mode.explanation)
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                            .multilineTextAlignment(.leading)
                                    }

                                    Spacer(minLength: 0)

                                    Image(systemName: settings.answerMode == mode ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(settings.answerMode == mode ? settings.theme.endColor : Color.secondary.opacity(0.35))
                                        .font(.title3)
                                }
                                .padding(16)
                                .cardBackground()
                                .overlay(
                                    RoundedRectangle(cornerRadius: Layout.cornerRadius, style: .continuous)
                                        .stroke(settings.answerMode == mode ? settings.theme.endColor : Color.clear, lineWidth: 2)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    // AI engine
                    VStack(alignment: .leading, spacing: 12) {
                        sectionHeader("AI Engine", systemImage: "cpu")

                        VStack(alignment: .leading, spacing: 12) {
                            Picker("AI Engine", selection: $settings.useOnlineAI) {
                                Text("Offline AI").tag(false)
                                Text("Online AI (Gemini)").tag(true)
                            }
                            .pickerStyle(.segmented)

                            if settings.useOnlineAI {
                                SecureField("Gemini API key", text: $settings.deepSeekAPIKey)
                                    .textFieldStyle(.roundedBorder)
                                    .autocorrectionDisabled()
                                    .textInputAutocapitalization(.never)

                                Text("Uses your own free Gemini API key over WiFi instead of the bundled offline model. Free tier has rate limits, and Google may use free-tier requests to improve their models.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(16)
                        .cardBackground()
                    }

                    NavigationLink {
                        TagsSettingsView()
                    } label: {
                        actionRowLabel("Manage Tags", systemImage: "tag.fill")
                    }
                    .buttonStyle(.plain)
                    .padding(16)
                    .cardBackground()

                    ModelSettingsView()

                    // Note writing pattern
                    VStack(alignment: .leading, spacing: 12) {
                        sectionHeader("Note Writing Pattern", systemImage: "text.format")

                        VStack(alignment: .leading, spacing: 12) {
                            TextEditor(text: $settings.notePattern)
                                .frame(minHeight: 90)
                                .padding(8)
                                .background(Color(.secondarySystemBackground))
                                .clipShape(RoundedRectangle(cornerRadius: 10))

                            Text("Give an example of how you like notes written, e.g. \"10/10/2025 Abc Restaurant entry = 20$\" — new notes the AI creates will follow that style. Currently used by Online AI only.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(16)
                        .cardBackground()
                    }

                    // Theme
                    VStack(alignment: .leading, spacing: 12) {
                        sectionHeader("Theme", systemImage: "paintpalette")

                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                            ForEach(AppTheme.allCases) { theme in
                                Button {
                                    withAnimation(.snappy) { settings.theme = theme }
                                } label: {
                                    VStack(spacing: 8) {
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .fill(theme.gradient)
                                            .frame(height: 48)
                                            .overlay(alignment: .bottomLeading) {
                                                VStack(alignment: .leading, spacing: 4) {
                                                    Capsule().fill(.white.opacity(0.85)).frame(width: 34, height: 5)
                                                    Capsule().fill(.white.opacity(0.5)).frame(width: 52, height: 5)
                                                }
                                                .padding(8)
                                            }
                                            .overlay(alignment: .topTrailing) {
                                                if settings.theme == theme {
                                                    Image(systemName: "checkmark.circle.fill")
                                                        .foregroundStyle(.white)
                                                        .padding(6)
                                                }
                                            }
                                        Text(theme.displayName)
                                            .font(.subheadline.weight(.medium))
                                            .foregroundStyle(.primary)
                                    }
                                    .padding(12)
                                    .cardBackground()
                                    .overlay(
                                        RoundedRectangle(cornerRadius: Layout.cornerRadius, style: .continuous)
                                            .stroke(settings.theme == theme ? theme.endColor : Color.clear, lineWidth: 2)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // Private notes
                    VStack(alignment: .leading, spacing: 12) {
                        sectionHeader("Privacy", systemImage: "lock")
                        NavigationLink {
                            PrivateNotesView()
                        } label: {
                            actionRowLabel("Mark Private Notes", systemImage: "lock.fill")
                        }
                        .buttonStyle(.plain)
                        .padding(16)
                        .cardBackground()
                    }

                    // Backup
                    VStack(alignment: .leading, spacing: 12) {
                        sectionHeader("Backup", systemImage: "externaldrive")

                        VStack(alignment: .leading, spacing: 12) {
                            Button {
                                prepareExport()
                            } label: {
                                actionRowLabel("Export All Notes", systemImage: "square.and.arrow.up")
                            }
                            .buttonStyle(.plain)

                            if let pendingExportURL {
                                ShareLink(item: pendingExportURL) {
                                    actionRowLabel("Share Backup File", systemImage: "arrow.up.doc")
                                }
                            }

                            Divider()

                            Button {
                                showingImporter = true
                            } label: {
                                actionRowLabel("Import Notes", systemImage: "square.and.arrow.down")
                            }
                            .buttonStyle(.plain)

                            Text("Export saves all your notes to one file. The file is locked with your app password. You need the same password to import it. Use Share, then Save to Files, and choose On My iPad or On My iPhone. Importing never deletes notes. If a note exists in both places, the newer one is kept.")
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            if let importStatusMessage {
                                Text(importStatusMessage)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(16)
                        .cardBackground()
                    }
                }
                .padding(20)
            }
            .background(AmbientBackground())
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .fileImporter(isPresented: $showingImporter, allowedContentTypes: [.item]) { result in
                handleImport(result)
            }
        }
    }

    private func sectionHeader(_ title: String, systemImage: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(settings.theme.gradient, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 4)
    }

    private func actionRowLabel(_ title: String, systemImage: String) -> some View {
        Label(title, systemImage: systemImage)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func prepareExport() {
        pendingExportURL = nil
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(notesStore.notes) else {
            importStatusMessage = "Couldn't prepare the export file."
            return
        }
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let filename = "SahandInfoNotes-\(formatter.string(from: Date())).json"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
        do {
            guard let locked = Vault.backup(data) else {
                importStatusMessage = "Couldn't lock the export file."
                return
            }
            try locked.write(to: url, options: .atomic)
            // Read the file back to make sure it is complete.
            let saved = try JSONDecoder().decode([Note].self, from: Vault.openBackup(Data(contentsOf: url)) ?? Data())
            guard saved.map({ [$0.id.uuidString, $0.title, $0.body] }) == notesStore.notes.map({ [$0.id.uuidString, $0.title, $0.body] }) else {
                importStatusMessage = "The backup didn't match your notes. Please try again."
                return
            }
            pendingExportURL = url
            importStatusMessage = "Backup ready: \(saved.count) notes. Now tap Share Backup File."
        } catch {
            importStatusMessage = "Couldn't prepare the export file."
        }
    }

    private func handleImport(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            let didStartAccessing = url.startAccessingSecurityScopedResource()
            defer { if didStartAccessing { url.stopAccessingSecurityScopedResource() } }
            do {
                guard let data = Vault.openBackup(try Data(contentsOf: url)) else {
                    importStatusMessage = "This backup was locked with a different password."
                    return
                }
                let decoded = try JSONDecoder().decode([Note].self, from: data)
                guard !decoded.isEmpty else {
                    importStatusMessage = "That file didn't contain any notes."
                    return
                }
                guard let result = notesStore.merge(decoded) else {
                    importStatusMessage = "Nothing was imported, because a safety copy of your current notes couldn't be saved."
                    return
                }
                let summary = "Backup has \(decoded.count) notes. Added \(result.added), updated \(result.updated), left \(result.kept) unchanged."
                importStatusMessage = summary
            } catch {
                importStatusMessage = "That file couldn't be read as a notes backup."
            }
        case .failure:
            importStatusMessage = "Import was cancelled or failed."
        }
    }
}

// MARK: - Date (Reminders)

enum DateFilterMode: Equatable {
    case mostUrgent
    case leastUrgent
    case dateRange(Date, Date)
    case completedOnly
    case notCompletedOnly
}

struct DateView: View {
    @EnvironmentObject var notesStore: NotesStore
    @EnvironmentObject var settings: SettingsStore

    @State private var filter: DateFilterMode = .mostUrgent
    @State private var showingDateRangeSheet = false
    @State private var rangeStart = Date()
    @State private var rangeEnd = Date().addingTimeInterval(7 * 24 * 60 * 60)
    @State private var path: [NotesListView.NoteDestination] = []
    @State private var categoryFilter: String? = nil

    private var isDateRangeSelected: Bool {
        if case .dateRange = filter { return true }
        return false
    }

    private var availableCategories: [String] {
        Set(notesStore.notes.filter { $0.reminderDate != nil }.map { $0.categoryEnglish }.filter { !$0.isEmpty }).sorted()
    }

    private var reminderNotes: [Note] {
        var withReminders = notesStore.notes.filter { $0.reminderDate != nil }
        if let categoryFilter, availableCategories.contains(categoryFilter) {
            withReminders = withReminders.filter { $0.categoryEnglish == categoryFilter }
        }
        switch filter {
        case .mostUrgent:
            return withReminders.sorted { $0.reminderDate! < $1.reminderDate! }
        case .leastUrgent:
            return withReminders.sorted { $0.reminderDate! > $1.reminderDate! }
        case .dateRange(let start, let end):
            return withReminders
                .filter { $0.reminderDate! >= start && $0.reminderDate! <= end }
                .sorted { $0.reminderDate! < $1.reminderDate! }
        case .completedOnly:
            return withReminders.filter { $0.isReminderCompleted }.sorted { $0.reminderDate! < $1.reminderDate! }
        case .notCompletedOnly:
            return withReminders.filter { !$0.isReminderCompleted }.sorted { $0.reminderDate! < $1.reminderDate! }
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        SelectablePill(title: "Most urgent", systemImage: "flame.fill", isSelected: filter == .mostUrgent) {
                            withAnimation(.snappy) { filter = .mostUrgent }
                        }
                        SelectablePill(title: "Least urgent", isSelected: filter == .leastUrgent) {
                            withAnimation(.snappy) { filter = .leastUrgent }
                        }
                        SelectablePill(title: "Date range", systemImage: "calendar", isSelected: isDateRangeSelected) {
                            showingDateRangeSheet = true
                        }
                        SelectablePill(title: "Done", systemImage: "checkmark.circle", isSelected: filter == .completedOnly) {
                            withAnimation(.snappy) { filter = .completedOnly }
                        }
                        SelectablePill(title: "Not done", systemImage: "circle", isSelected: filter == .notCompletedOnly) {
                            withAnimation(.snappy) { filter = .notCompletedOnly }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }

                if !availableCategories.isEmpty {
                    CategoryChipsRow(categories: availableCategories, selection: $categoryFilter, allLabel: "All Categories")
                }

                Group {
                    if reminderNotes.isEmpty {
                        ContentUnavailableView {
                            Label("No Reminders", systemImage: "calendar")
                        } description: {
                            Text("Ask the AI to remind you about a note, and it'll show up here.")
                        }
                    } else {
                        List {
                            ForEach(Array(reminderNotes.enumerated()), id: \.element.id) { index, note in
                                Button {
                                    path.append(NotesListView.NoteDestination(id: note.id))
                                } label: {
                                    reminderRow(note: note, urgencyColor: urgencyColor(index: index, total: reminderNotes.count))
                                }
                                .buttonStyle(.plain)
                                .listRowSeparator(.hidden)
                                .listRowBackground(Color.clear)
                                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                            }
                        }
                        .listStyle(.plain)
                        .scrollContentBackground(.hidden)
                        .animation(.snappy, value: reminderNotes)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(AmbientBackground())
            .navigationTitle("Date")
            .sheet(isPresented: $showingDateRangeSheet) {
                dateRangeSheet
            }
            .navigationDestination(for: NotesListView.NoteDestination.self) { dest in
                NoteDetailView(noteID: dest.id)
            }
        }
    }

    private var dateRangeSheet: some View {
        NavigationStack {
            Form {
                DatePicker("From", selection: $rangeStart, displayedComponents: [.date, .hourAndMinute])
                DatePicker("To", selection: $rangeEnd, displayedComponents: [.date, .hourAndMinute])
            }
            .navigationTitle("Date Range")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Apply") {
                        filter = .dateRange(rangeStart, rangeEnd)
                        showingDateRangeSheet = false
                    }
                }
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { showingDateRangeSheet = false }
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func reminderRow(note: Note, urgencyColor: Color) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Button {
                toggleCompleted(note)
            } label: {
                Image(systemName: note.isReminderCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(note.isReminderCompleted ? Color.secondary : urgencyColor)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 5) {
                Text(note.title.isEmpty ? "Untitled" : note.title)
                    .font(.title3.weight(.semibold))
                    .fontDesign(.serif)
                    .foregroundStyle(note.isReminderCompleted ? .secondary : .primary)
                    .strikethrough(note.isReminderCompleted)

                Text(note.previewText)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)

                if let date = note.reminderDate {
                    Label(reminderDateFormatter.string(from: date), systemImage: "calendar")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(note.isReminderCompleted ? Color.secondary : urgencyColor)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(urgencyColor.opacity(note.isReminderCompleted ? 0 : 0.6), lineWidth: 1.5)
        )
        .shadow(color: urgencyColor.opacity(note.isReminderCompleted ? 0 : 0.3), radius: 12, x: 0, y: 4)
    }

    private func toggleCompleted(_ note: Note) {
        var updated = note
        updated.isReminderCompleted.toggle()
        notesStore.update(updated)
    }

    private func urgencyColor(index: Int, total: Int) -> Color {
        guard total > 1 else { return Color(red: 1.0, green: 0.23, blue: 0.19) }
        let t = Double(index) / Double(total - 1) // 0 = most urgent ... 1 = least urgent

        let red = (r: 1.0, g: 0.23, b: 0.19)
        let yellow = (r: 1.0, g: 0.80, b: 0.0)
        let green = (r: 0.20, g: 0.78, b: 0.35)

        func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }

        if t <= 0.5 {
            let local = t / 0.5
            return Color(red: lerp(red.r, yellow.r, local), green: lerp(red.g, yellow.g, local), blue: lerp(red.b, yellow.b, local))
        } else {
            let local = (t - 0.5) / 0.5
            return Color(red: lerp(yellow.r, green.r, local), green: lerp(yellow.g, green.g, local), blue: lerp(yellow.b, green.b, local))
        }
    }

    private var reminderDateFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }
}

// MARK: - Root

struct ContentView: View {
    @EnvironmentObject var settings: SettingsStore

    var body: some View {
        TabView {
            NotesListView()
                .tabItem { Label("Notes", systemImage: "note.text") }
            FoldersView()
                .tabItem { Label("Folders", systemImage: "folder") }
            AskView()
                .tabItem { Label("Ask", systemImage: "sparkles") }
            RemindersView()
                .tabItem { Label("Date", systemImage: "calendar") }
        }
        .tint(settings.theme.endColor)
    }
}

@main
struct SahandInfoApp: App {
    init() {
        // Must be set early, so a tapped notification is not missed.
        UNUserNotificationCenter.current().delegate = NotificationRouter.shared
    }

    @StateObject private var settings = SettingsStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(settings)
        }
    }
}
