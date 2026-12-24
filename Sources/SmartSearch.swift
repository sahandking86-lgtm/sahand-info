import Foundation
import SQLite3

/// Keyword search (SQLite FTS5, BM25). Built in memory for each question, so it
/// is never out of date and nothing extra is stored on the device.
enum KeywordIndex {
    static let skip: Set<String> = QuestionAnswerer.stopWords.union([
        "go", "went", "visit", "visited", "last", "first", "time", "times", "often", "ever", "have", "had",
        "been", "get", "got", "find", "show", "note", "notes", "ago", "yesterday", "today", "week", "month", "year"
    ])

    /// Makes Arabic/Kurdish letter and digit variants match each other.
    static func clean(_ text: String) -> String {
        var out = text.replacingOccurrences(of: "ي", with: "ی").replacingOccurrences(of: "ك", with: "ک")
        for (i, pair) in zip("٠١٢٣٤٥٦٧٨٩", "۰۱۲۳۴۵۶۷۸۹").enumerated() {
            out = out.replacingOccurrences(of: String(pair.0), with: String(i))
                .replacingOccurrences(of: String(pair.1), with: String(i))
        }
        return out
    }

    static func terms(from question: String) -> [String] {
        QuestionAnswerer.tokenize(clean(question)).filter { !skip.contains($0) }
    }

    static func search(_ terms: [String], in notes: [Note]) -> [Note] {
        let phrases: [String] = terms.compactMap { term in
            let words = QuestionAnswerer.tokenize(clean(term)).filter { $0.count > 1 }
            if words.isEmpty || words.allSatisfy({ skip.contains($0) }) { return nil }
            return "\"" + words.joined(separator: " ") + "\"*"
        }
        guard !phrases.isEmpty else { return [] }

        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        guard sqlite3_open(":memory:", &db) == SQLITE_OK,
              sqlite3_exec(db, "CREATE VIRTUAL TABLE n USING fts5(title, body, tokenize='unicode61 remove_diacritics 2')", nil, nil, nil) == SQLITE_OK
        else { return [] }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

        var insert: OpaquePointer?
        sqlite3_prepare_v2(db, "INSERT INTO n(rowid, title, body) VALUES (?, ?, ?)", -1, &insert, nil)
        for (index, note) in notes.enumerated() {
            sqlite3_bind_int64(insert, 1, Int64(index))
            sqlite3_bind_text(insert, 2, clean("\(note.title) \(note.categoryEnglish) \(note.tags.map { $0.label }.joined(separator: " "))"), -1, transient)
            sqlite3_bind_text(insert, 3, clean(note.body), -1, transient)
            sqlite3_step(insert)
            sqlite3_reset(insert)
        }
        sqlite3_finalize(insert)

        var query: OpaquePointer?
        defer { sqlite3_finalize(query) }
        sqlite3_prepare_v2(db, "SELECT rowid FROM n WHERE n MATCH ? ORDER BY bm25(n, 2.0, 1.0)", -1, &query, nil)
        sqlite3_bind_text(query, 1, phrases.joined(separator: " OR "), -1, transient)
        var found: [Note] = []
        while sqlite3_step(query) == SQLITE_ROW {
            found.append(notes[Int(sqlite3_column_int64(query, 0))])
        }
        return found
    }
}

/// All date work is done here in code, never by the model.
enum DateLogic {
    static let calendar = Calendar(identifier: .gregorian)

    static func show(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "d/M/yyyy"
        return f.string(from: date)
    }

    private static func groups(_ pattern: String, _ text: String) -> [[String]] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return [] }
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { match in
            (1..<match.numberOfRanges).map { ns.substring(with: match.range(at: $0)) }
        }
    }

    /// Written dates, read as day/month/year (or year-month-day).
    static func written(in text: String) -> [Date] {
        func make(_ y: Int, _ m: Int, _ d: Int) -> Date? {
            let month = m > 12 ? d : m
            let day = m > 12 ? m : d
            guard (1...12).contains(month), (1...31).contains(day) else { return nil }
            return calendar.date(from: DateComponents(year: y, month: month, day: day, hour: 12))
        }
        let clean = KeywordIndex.clean(text)
        let dmy = groups(#"(?<!\d)(\d{1,2})[/.\-](\d{1,2})[/.\-](\d{4})(?!\d)"#, clean)
            .compactMap { make(Int($0[2]) ?? 0, Int($0[1]) ?? 0, Int($0[0]) ?? 0) }
        let ymd = groups(#"(?<!\d)(\d{4})-(\d{1,2})-(\d{1,2})(?!\d)"#, clean)
            .compactMap { make(Int($0[0]) ?? 0, Int($0[1]) ?? 0, Int($0[2]) ?? 0) }
        return dmy + ymd
    }

    /// The day a sentence is about, counted from the note's own date.
    static func day(of line: String, noteDate: Date) -> Date {
        if let date = written(in: line).first { return date }
        let text = KeywordIndex.clean(line).lowercased()
        func back(_ part: Calendar.Component, _ amount: Int) -> Date {
            calendar.date(byAdding: part, value: -amount, to: noteDate) ?? noteDate
        }
        func has(_ words: [String]) -> Bool { words.contains { text.contains($0) } }

        if has(["day before yesterday", "پێرێ"]) { return back(.day, 2) }
        if has(["yesterday", "last night", "دوێنێ"]) { return back(.day, 1) }
        if let g = groups(#"(\d+) (day|week|month|year)s? ago"#, text).first, let n = Int(g[0]) {
            switch g[1] {
            case "day": return back(.day, n)
            case "week": return back(.day, 7 * n)
            case "month": return back(.month, n)
            default: return back(.year, n)
            }
        }
        if has(["last week", "هەفتەی ڕابردوو", "هەفتەی پێشوو"]) { return back(.day, 7) }
        if has(["last month", "مانگی ڕابردوو"]) { return back(.month, 1) }
        if has(["last year", "پار ساڵ"]) { return back(.year, 1) }
        let weekdays = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
        if let index = weekdays.firstIndex(where: { text.contains("last " + $0) }) {
            let gap = (calendar.component(.weekday, from: noteDate) - (index + 1) + 7) % 7
            return back(.day, gap == 0 ? 7 : gap)
        }
        return noteDate
    }

    /// The newest day a note could be talking about. Used to order "when did I last".
    static func newestDay(_ note: Note) -> Date {
        let past = written(in: note.body).filter { $0 <= Date() }
        return max(note.dateCreated, past.max() ?? note.dateCreated)
    }
}

struct FoundAnswer {
    var text: String
    var noteIDs: [UUID] = []
    var value: String = ""
}

/// Offline question answering. The model only reads a few notes at a time.
@MainActor
enum SmartSearch {
    private static func json(_ system: String, _ user: String) async -> [String: Any]? {
        for _ in 0..<2 {
            guard let raw = await LocalAI.shared.complete(system: system, user: user),
                  let a = raw.firstIndex(of: "{"), let b = raw.lastIndex(of: "}"), a < b,
                  let data = String(raw[a...b]).data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            else { continue }
            return object
        }
        return nil
    }

    /// Small models sometimes write 1 as "1".
    private static func number(_ value: Any?) -> Int? {
        (value as? Int) ?? (value as? String).flatMap { Int($0) }
    }

    /// Cuts a long note into small pieces around the matching lines.
    private static func pieces(_ note: Note, terms: [String]) -> [String] {
        if note.body.count <= 900 { return [note.body] }
        let lines = note.body.components(separatedBy: "\n")
        var keep = Set<Int>()
        for (i, line) in lines.enumerated() {
            let low = KeywordIndex.clean(line).lowercased()
            if terms.contains(where: { low.contains($0.lowercased()) }) {
                keep.formUnion([max(i - 1, 0), i, min(i + 1, lines.count - 1)])
            }
        }
        let text = keep.isEmpty ? note.body : keep.sorted().map { lines[$0] }.joined(separator: "\n")
        var result: [String] = []
        var rest = Substring(text)
        while !rest.isEmpty {
            result.append(String(rest.prefix(900)))
            rest = rest.dropFirst(900)
        }
        return result
    }

    private static func block(_ items: [(note: Note, text: String)]) -> String {
        items.enumerated().map { (i, item) -> String in
            return "Note \(i + 1) (written \(DateLogic.show(item.note.dateCreated))):\nTitle: \(item.note.title)\n\(item.text)"
        }.joined(separator: "\n\n")
    }

    /// Returns nil when the message is a command (create, delete...), not a question.
    static func answer(question: String, previous: String, notes: [Note], ignore: [String] = [], useAllIfNone: Bool = false) async -> FoundAnswer? {
        let low = question.lowercased()
        let commands = ["create", "add", "delete", "remove", "update", "change", "edit", "rename", "remind", "set", "mark", "make", "write", "save", "categorize", "tag"]
        let first = QuestionAnswerer.tokenize(low).first { !["please", "can", "could", "you"].contains($0) } ?? ""
        if commands.contains(first) { return nil }

        if !ModelStore.shared.isReady {
            return FoundAnswer(text: "Download a model first in Settings, under Offline Model.")
        }

        let plan = await json("""
        You prepare a search in the user's notes. Do not answer. Reply ONLY with JSON:
        {"type":"question","subject":"","words":[]}
        type: "last" (when was the last time), "first" (when was the first time), "count" (how many times), "command" (asks to create, change or delete a note), otherwise "question".
        subject: the thing or place asked about.
        words: up to 8 other spellings, short forms and closely related names, no general words. Example for McDonald's: ["McDonalds","macdonalds","McD","Big Mac"].
        """, "Earlier question: \(previous)\nQuestion: \(question)")

        if plan == nil {
            return FoundAnswer(text: "The AI model didn't give a usable reply. Try again, or pick a smaller model in Settings.")
        }
        var type = plan?["type"] as? String ?? "question"
        if type == "command" && !low.contains("?") { return nil }
        if low.contains("last time") || (low.hasPrefix("when") && low.contains(" last ")) { type = "last" }
        if low.contains("first time") || (low.hasPrefix("when") && low.contains(" first ")) { type = "first" }
        if low.contains("how many times") || low.contains("how often") { type = "count" }

        let subject = plan?["subject"] as? String ?? ""
        var terms = KeywordIndex.terms(from: question) + KeywordIndex.terms(from: subject)
        terms += (plan?["words"] as? [String] ?? [])
        var ignored: Set<String> = ["folder"]
        for word in ignore { ignored.formUnion(QuestionAnswerer.tokenize(word.lowercased())) }
        terms.removeAll { ignored.contains($0.lowercased()) }
        var matches = KeywordIndex.search(terms, in: notes)
        if matches.isEmpty && !previous.isEmpty {
            matches = KeywordIndex.search(KeywordIndex.terms(from: previous), in: notes)
        }
        if matches.isEmpty && useAllIfNone {
            matches = notes.sorted { $0.dateCreated > $1.dateCreated }
        }
        if matches.isEmpty { return FoundAnswer(text: "I couldn't find anything about that in your notes.") }

        if type == "last" || type == "first" || type == "count" {
            return await events(type: type, subject: subject.isEmpty ? question : subject, terms: terms, matches: matches)
        }

        var best: [(note: Note, text: String)] = []
        for note in matches.prefix(12) {
            for piece in pieces(note, terms: terms).prefix(2) { best.append((note: note, text: piece)) }
        }
        for start in stride(from: 0, to: best.count, by: 3) {
            let batch = Array(best[start..<min(start + 3, best.count)])
            let reply = await json("""
            Answer the question using ONLY these notes. Words like "yesterday" count from that note's date.
            Reply ONLY with JSON: {"found":true,"answer":"short answer","note":1,"value":"exact password, number or price to copy, or empty"}
            If these notes do not contain the answer, reply {"found":false}. Never guess.
            """, "\(block(batch))\n\nQuestion: \(question)")
            if reply?["found"] as? Bool == true, let text = reply?["answer"] as? String,
               let n = number(reply?["note"]), batch.indices.contains(n - 1) {
                return FoundAnswer(text: text, noteIDs: [batch[n - 1].note.id], value: reply?["value"] as? String ?? "")
            }
        }
        return FoundAnswer(text: "I couldn't find the answer in your notes. These are the closest ones.", noteIDs: matches.prefix(3).map { $0.id })
    }

    private static func events(type: String, subject: String, terms: [String], matches: [Note]) async -> FoundAnswer {
        var ordered = matches.map { (note: $0, newest: DateLogic.newestDay($0)) }
        ordered.sort { $0.newest > $1.newest }
        var items: [(note: Note, text: String, newest: Date)] = []
        for entry in ordered {
            for piece in pieces(entry.note, terms: terms) {
                items.append((note: entry.note, text: piece, newest: entry.newest))
            }
        }
        var visits: [(day: Date, note: Note, line: String)] = []
        var unread = Set<UUID>()
        var start = 0
        while start < items.count {
            if type == "last", let latest = visits.map({ $0.day }).max(),
               DateLogic.calendar.startOfDay(for: items[start].newest) < DateLogic.calendar.startOfDay(for: latest) {
                break
            }
            let batch = items[start..<min(start + 3, items.count)].map { (note: $0.note, text: $0.text) }
            start += 3
            let reply = await json("""
            For each note, find times it says the user ACTUALLY did this or went there: "\(subject)".
            Plans, wishes, "want to", "will", "should" and other people's visits do NOT count.
            Reply ONLY with JSON: {"results":[{"note":1,"visits":["exact words copied from the note, with any date or time words"]}]}
            Use an empty list if it did not happen. Include every note.
            """, block(batch))
            guard let results = reply?["results"] as? [[String: Any]] else {
                unread.formUnion(batch.map { $0.note.id })
                continue
            }
            for result in results {
                guard let n = number(result["note"]), batch.indices.contains(n - 1) else { continue }
                let note = batch[n - 1].note
                for line in result["visits"] as? [String] ?? [] where !line.isEmpty {
                    let day = DateLogic.day(of: line, noteDate: note.dateCreated)
                    // A date after both the note and today is a plan.
                    if day > max(note.dateCreated.addingTimeInterval(86400), Date()) { continue }
                    visits.append((day, note, line))
                }
            }
        }

        let warning = unread.isEmpty ? "" : " Warning: I couldn't check \(unread.count) note(s), so this may be incomplete."
        visits.sort { $0.day < $1.day }
        guard let pick = type == "first" ? visits.first : visits.last else {
            return FoundAnswer(text: "I found notes about this, but none saying it actually happened." + warning, noteIDs: matches.prefix(3).map { $0.id })
        }
        if type == "count" {
            var days: [String] = []
            for visit in visits where !days.contains(DateLogic.show(visit.day)) { days.append(DateLogic.show(visit.day)) }
            var ids: [UUID] = []
            for visit in visits where !ids.contains(visit.note.id) { ids.append(visit.note.id) }
            return FoundAnswer(text: "I found \(days.count) day(s): \(days.joined(separator: ", "))." + warning, noteIDs: ids)
        }
        let word = type == "first" ? "first" : "last"
        return FoundAnswer(text: "The \(word) time was \(DateLogic.show(pick.day)). The note says: “\(pick.line)”" + warning, noteIDs: [pick.note.id])
    }
}
