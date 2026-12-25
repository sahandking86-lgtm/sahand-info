import Foundation

enum AssistantOutcome {
    case answer(FoundAnswer)
    case done(String, PendingUndoAction?)
    case confirmDelete(Note)
    case open(Note, String)
}

/// Offline assistant: first work out what the user means, then chat, search or act.
/// The model only chooses; the code below does the changes.
@MainActor
enum Assistant {
    private static func route(_ message: String, context: String) async -> [String: Any] {
        let system = """
        You are the assistant inside the user's notes app. Decide what the user wants. Do not answer. Reply ONLY with JSON:
        {"do":"chat","target":"","title":"","text":"","when":""}
        "do" is one of:
        chat: greetings, small talk, general knowledge, ideas, writing, translating, math, advice, questions about you
        search: asks about something the user saved or did (their visits, payments, passwords, plans, people, dates)
        create: make a new note (title, text)
        add: add text to an existing note (target, text)
        edit: change or correct an existing note (target, text = the change)
        delete, open, lock: delete, show, or make private a note (target)
        remind: set a reminder (target, when; text if it is something new)
        done: mark a reminder finished (target)
        category: put a note in a category (target, text)
        theme: change the app colour (text: classic, sunset, forest, ocean, rose, amber, mint, berry, slate or plum)
        thinking: turn "think harder" on or off (text: on or off)
        "target" is words from the note's name. "when" uses yyyy-MM-dd'T'HH:mm:ss. Now is \(AIProtocol.reminderDateFormatter.string(from: Date())).
        Use the earlier messages to understand words like "it" or "that one".
        Examples: "hi how are you" -> chat. "what is the capital of Japan" -> chat. "how much was the gym" -> search.
        """
        guard let raw = await LocalAI.shared.complete(system: system, user: "\(context)New message: \(message)", allowThink: false),
              let a = raw.firstIndex(of: "{"), let b = raw.lastIndex(of: "}"), a < b,
              let data = String(raw[a...b]).data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return [:] }
        return object
    }

    /// Reads "in 10 minutes" or "tomorrow at 5pm" from the message.
    private static func readTime(_ message: String) -> (date: Date, words: String)? {
        let ns = message as NSString
        let whole = NSRange(location: 0, length: ns.length)
        if let regex = try? NSRegularExpression(pattern: #"in (\d+) (minute|min|hour|day|week)s?"#, options: .caseInsensitive),
           let m = regex.firstMatch(in: message, range: whole), let n = Double(ns.substring(with: m.range(at: 1))) {
            let unit: String = ns.substring(with: m.range(at: 2)).lowercased()
            let sizes: [String: Double] = ["minute": 60, "min": 60, "hour": 3600, "day": 86400, "week": 604800]
            let seconds: Double = n * (sizes[unit] ?? 60)
            return (date: Date().addingTimeInterval(seconds), words: ns.substring(with: m.range))
        }
        let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue)
        if let m = detector?.firstMatch(in: message, range: whole), let date = m.date {
            return (date: date, words: ns.substring(with: m.range))
        }
        return nil
    }

    private static func say(_ text: String) -> AssistantOutcome { .answer(FoundAnswer(text: text)) }

    static func handle(_ message: String, history: [ConversationTurn], store: NotesStore, settings: SettingsStore) async -> AssistantOutcome {
        if !ModelStore.shared.isReady { return say("Download a model first in Settings, under Offline Model.") }

        var context: String = ""
        for turn in history.suffix(8) {
            let who: String = turn.role == "user" ? "User" : "You"
            let said: String = String(turn.text.prefix(300))
            context += "\(who) said: \(said)\n"
        }
        let previous = history.last(where: { $0.role == "user" })?.text ?? ""
        let plan = await route(message, context: context)
        func field(_ key: String) -> String {
            (plan[key] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        }

        var action = field("do").lowercased()
        let low = message.lowercased()
        if ["when did i", "how many times", "my notes", "did i ever"].contains(where: { low.contains($0) }) && action == "chat" {
            action = "search"
        }

        // Which folder to scan: one named in the message, else the one picked in Ask.
        var scope = FolderStore.shared.mentioned(in: message, notes: store.notes)
        if !scope.isEmpty && action == "chat" { action = "search" }
        if scope.isEmpty {
            let picked = UserDefaults.standard.string(forKey: "sahand_info_ask_folder") ?? ""
            if FolderStore.shared.all(store.notes).contains(where: { $0.name == picked }) { scope = [picked] }
        }
        // "Remind" is recognised by the code, not left to the model.
        if low.contains("remind") && action != "done" { action = "remind" }
        let target = field("target")
        let text = field("text")
        let open = store.notes.filter { !$0.isPrivate } // notes the AI may read or change
        // Only an exact or clear title match, so the wrong note is not changed.
        func find(_ list: [Note]) -> Note? {
            let wanted = target.lowercased()
            if wanted.isEmpty { return nil }
            if let exact = list.first(where: { $0.title.lowercased() == wanted }) { return exact }
            let close = list.filter {
                let title = $0.title.lowercased()
                return title.count >= 3 && title != "untitled" && (title.contains(wanted) || wanted.contains(title))
            }
            if let best = close.first { return best }
            return QuestionAnswerer.topMatchingNotes(for: target, in: list, limit: 1).first
        }
        func name(_ note: Note) -> String { note.title.isEmpty ? "Untitled" : note.title }
        func change(_ note: Note, _ reply: String, _ edit: (inout Note) -> Void) -> AssistantOutcome {
            var updated = note
            edit(&updated)
            updated.dateModified = Date()
            store.update(updated)
            return .done(reply, .restoreNote(note))
        }
        let missing = say("I couldn't find that note. Tell me its title.")

        switch action {
        case "search":
            let readable = scope.isEmpty ? open : open.filter { scope.contains($0.folderName) }
            if !scope.isEmpty {
                if readable.isEmpty { return say("That folder has no notes the AI can read.") }
                if ["what's in", "what’s in", "what is in", "list "].contains(where: { low.contains($0) }) {
                    return .answer(FoundAnswer(text: readable.map { "• " + name($0) }.joined(separator: "\n"), noteIDs: readable.map { $0.id }))
                }
            }
            // Turn a follow-up like "and how much was it?" into a full question.
            var question = message
            if !history.isEmpty,
               let full = await LocalAI.shared.complete(
                   system: "Rewrite the new message as one complete question. Replace words like it, that or there with what they mean in the earlier messages. If it is already complete, repeat it. Keep the same language. Reply with ONLY the question.",
                   user: "\(context)New message: \(message)", allowThink: false),
               full.count < 200 {
                question = full
            }
            if let found = await SmartSearch.answer(question: question, previous: previous, notes: readable, ignore: scope, useAllIfNone: !scope.isEmpty) {
                return .answer(found)
            }
        case "create":
            let title = field("title")
            var note = Note(title: title.isEmpty ? "Untitled" : title, body: text)
            note.folderName = scope.first ?? ""
            store.add(note)
            return .done("Created the note “\(name(note))”.", .removeNote(note.id))
        case "add":
            if text.isEmpty { return missing }
            let inFolder = scope.isEmpty ? open : open.filter { scope.contains($0.folderName) }
            guard let note = find(inFolder) else {
                guard let folder = scope.first else { return missing }
                var new = Note(title: text, body: "")
                new.folderName = folder
                store.add(new)
                return .done("Added a note in \(folder).", .removeNote(new.id))
            }
            return change(note, "Added to “\(name(note))”.") {
                let gap: String = $0.body.isEmpty ? "" : "\n"
                $0.body = "\($0.body)\(gap)\(text)"
            }
        case "edit":
            guard let note = find(open) else { return missing }
            guard note.body.count < 1500 else { return say("“\(name(note))” is too long for me to rewrite safely.") }
            let body = await LocalAI.shared.complete(
                system: "Apply the requested change to the note. Reply with ONLY the complete new note text. Keep everything else exactly.",
                user: "Note:\n\(note.body)\n\nRequest: \(message)", allowThink: false)
            guard let body else { return say("I couldn't rewrite that note. Nothing was changed.") }
            // Never replace a note with a cut-off reply.
            let shorten = ["remove", "delete", "short"].contains { low.contains($0) }
            guard shorten || body.count * 2 >= note.body.count else { return say("The rewrite looked incomplete, so nothing was changed.") }
            guard let latest = store.notes.first(where: { $0.id == note.id }), latest.body == note.body else {
                return say("The note changed while I was working, so I left it alone.")
            }
            return change(latest, "Updated “\(name(latest))”. Please check it, or tap Undo.") { $0.body = body }
        case "delete":
            guard let note = find(open) else { return missing }
            return .confirmDelete(note)
        case "open":
            guard let note = find(store.notes) else { return missing }
            return .open(note, "Opening “\(name(note))”.")
        case "lock":
            guard let note = find(store.notes) else { return missing }
            store.setPrivate([note.id], true)
            return .done("“\(name(note))” is now Private.", nil)
        case "remind":
            var spoken = readTime(message)
            if spoken == nil {
                var when: String = field("when")
                if when.count == 16 { when += ":00" }
                if let date = AIProtocol.reminderDateFormatter.date(from: when) { spoken = (date: date, words: "") }
            }
            guard var date = spoken?.date else { return say("When? For example: remind me to call mom tomorrow at 5pm.") }
            if date < Date() { date = date.addingTimeInterval(86400) }
            guard date > Date() else { return say("That time is in the past.") }
            var title: String = message
            if let words = spoken?.words, !words.isEmpty { title = title.replacingOccurrences(of: words, with: "") }
            title = title.replacingOccurrences(of: #"(?i)^\s*(please\s+)?(can you\s+)?remind me\s*(to|about|of)?\s*"#, with: "", options: .regularExpression)
            title = title.trimmingCharacters(in: .whitespacesAndNewlines)
            if title.isEmpty || title == "it" { title = text.isEmpty ? "Reminder" : text }
            let item = NoteReminder(title: title, date: date, alarm: low.contains("alarm"))
            ReminderCenter.askPermission()
            let shown: String = date.formatted(date: .abbreviated, time: .shortened)
            if var note = find(open) { // never a Private note
                note.reminders.append(item)
                store.update(note)
                return .done("Reminder set for \(shown) on “\(name(note))”.", nil)
            }
            var note = Note(title: title, body: "")
            note.reminders = [item]
            store.add(note)
            return .done("Reminder set for \(shown).", .removeNote(note.id))
        case "done":
            guard let note = find(open) else { return missing }
            return change(note, "Marked the reminders on “\(name(note))” as done.") {
                $0.isReminderCompleted = true
                for i in $0.reminders.indices { $0.reminders[i].done = true }
            }
        case "category":
            guard let note = find(open), !text.isEmpty else { return missing }
            return change(note, "Put “\(name(note))” in \(text).") { $0.categoryEnglish = text; $0.categoryKurdish = "" }
        case "theme":
            guard let theme = AppTheme(rawValue: text.lowercased()) else {
                let choices: String = AppTheme.allCases.map { $0.displayName }.joined(separator: ", ")
                return say("I can use: \(choices).")
            }
            settings.theme = theme
            return .done("Theme changed to \(theme.displayName).", nil)
        case "thinking":
            let on = !text.lowercased().contains("off")
            UserDefaults.standard.set(on, forKey: "sahand_info_think_harder")
            return .done("Think harder is now \(on ? "on" : "off").", nil)
        default:
            break
        }

        let reply = await LocalAI.shared.complete(
            system: "You are a friendly, helpful assistant inside the user's notes app. Answer in the user's language. In this reply you cannot see their notes, so never invent facts about them or claim you changed anything.",
            user: "\(context)User says: \(message)")
        return say(reply ?? "I couldn't answer that. Please try again.")
    }
}
