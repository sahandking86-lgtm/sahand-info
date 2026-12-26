import SwiftUI
import UserNotifications

struct NoteReminder: Codable, Hashable, Identifiable {
    var id = UUID()
    var title: String
    var date: Date
    var excerpt: String = ""
    var alarm: Bool = false
    var done: Bool = false
}

extension Note {
    /// New reminders, plus the single old-style one if the note has it.
    var allReminders: [NoteReminder] {
        var list: [NoteReminder] = reminders
        if let old = reminderDate {
            list.append(NoteReminder(id: id, title: title, date: old, done: isReminderCompleted))
        }
        return list
    }
}

enum ReminderCenter {
    private static var last: Task<Void, Never>? = nil
    private static var lastError: String = ""

    /// Sends a notification in 10 seconds and reports what iOS says.
    static func test() async -> String {
        let center = UNUserNotificationCenter.current()
        var lines: [String] = []
        do {
            let ok = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            lines.append(ok ? "Permission: allowed" : "Permission: NOT allowed")
        } catch {
            lines.append("Permission error: \(error.localizedDescription)")
        }
        let status = await center.notificationSettings()
        lines.append(status.alertSetting == .enabled ? "Banners: on" : "Banners: OFF")
        lines.append(status.soundSetting == .enabled ? "Sound: on" : "Sound: OFF")

        let content = UNMutableNotificationContent()
        content.title = "Sahand Info test"
        content.body = "Notifications work."
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 10, repeats: false)
        do {
            try await center.add(UNNotificationRequest(identifier: "test-sahand", content: content, trigger: trigger))
            lines.append("Test sent. Wait 10 seconds.")
        } catch {
            lines.append("Could not schedule: \(error.localizedDescription)")
        }
        let pending = await center.pendingNotificationRequests()
        let mine: Int = pending.filter { $0.identifier.hasPrefix("sahand-") }.count
        lines.append("Waiting: \(pending.count), from your reminders: \(mine)")
        if !lastError.isEmpty { lines.append("Last reminder error: \(lastError)") }
        return lines.joined(separator: "\n")
    }

    static func askPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    /// Rebuilds this app's scheduled notifications from the notes.
    static func sync(_ notes: [Note]) {
        let previous = last
        last = Task {
            await previous?.value
            let center = UNUserNotificationCenter.current()
            let pending = await center.pendingNotificationRequests()
            let mine: [String] = pending.map { $0.identifier }.filter { $0.hasPrefix("sahand-") }
            center.removePendingNotificationRequests(withIdentifiers: mine)

            var wanted: [(note: UUID, item: NoteReminder)] = []
            for note in notes {
                for item in note.allReminders where !item.done && item.date > Date() {
                    wanted.append((note: note.id, item: item))
                }
            }
            wanted.sort { $0.item.date < $1.item.date }

            var used = 0 // iOS keeps only 64 waiting notifications
            for entry in wanted {
                let rings: Int = entry.item.alarm ? 6 : 1 // an "alarm" repeats every 30 seconds
                for ring in 0..<rings where used < 60 {
                    let content = UNMutableNotificationContent()
                    content.title = entry.item.title
                    content.body = "Tap to open your note." // note text is never put here
                    content.sound = .default
                    content.userInfo = ["note": entry.note.uuidString, "reminder": entry.item.id.uuidString]
                    let when: Date = entry.item.date.addingTimeInterval(Double(ring) * 30)
                    let wait: TimeInterval = max(1, when.timeIntervalSinceNow)
                    let trigger = UNTimeIntervalNotificationTrigger(timeInterval: wait, repeats: false)
                    let name: String = "sahand-\(entry.item.id.uuidString)-\(ring)"
                    do {
                        try await center.add(UNNotificationRequest(identifier: name, content: content, trigger: trigger))
                        lastError = ""
                    } catch {
                        lastError = error.localizedDescription
                    }
                    used += 1
                }
            }
        }
    }
}

struct NoteTarget: Identifiable {
    let id: UUID
    let excerpt: String?
}

/// Remembers which note a tapped notification belongs to.
final class NotificationRouter: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationRouter()
    @Published var tapped: (note: UUID, reminder: UUID)? = nil

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .list])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let info = response.notification.request.content.userInfo
        if let n = info["note"] as? String, let r = info["reminder"] as? String,
           let note = UUID(uuidString: n), let reminder = UUID(uuidString: r) {
            center.removePendingNotificationRequests(withIdentifiers: (0..<6).map { "sahand-\(r)-\($0)" })
            DispatchQueue.main.async { self.tapped = (note: note, reminder: reminder) }
        }
        completionHandler()
    }
}

struct ReminderSheet: View {
    var noteID: UUID? = nil
    var excerpt: String = ""
    @EnvironmentObject var notesStore: NotesStore
    @Environment(\.dismiss) var dismiss
    @State var title = ""
    @State var date = Date().addingTimeInterval(3600)
    @State var alarm = false
    @State var chosen: UUID? = nil

    var body: some View {
        NavigationStack {
            Form {
                Section("Title on the notification") {
                    TextField("For example: Pay rent", text: $title)
                }
                Section("Date and time") {
                    DatePicker("When", selection: $date, in: Date()...)
                        .datePickerStyle(.graphical)
                }
                Section {
                    Toggle("Ring like an alarm (repeats)", isOn: $alarm)
                    if noteID == nil {
                        Picker("Note", selection: $chosen) {
                            Text("New note").tag(UUID?.none)
                            ForEach(notesStore.notes) { Text($0.title).tag(UUID?.some($0.id)) }
                        }
                        .pickerStyle(.navigationLink)
                    }
                } footer: {
                    Text("The title can be seen on your lock screen, so don't write secrets in it.")
                }
            }
            .navigationTitle("Set Reminder")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() } }
            }
        }
    }

    private func save() {
        ReminderCenter.askPermission()
        let typed: String = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let name: String = typed.isEmpty ? "Reminder" : typed
        let item = NoteReminder(title: name, date: date, excerpt: excerpt, alarm: alarm)
        if let id = noteID ?? chosen, var note = notesStore.notes.first(where: { $0.id == id }) {
            note.reminders.append(item)
            notesStore.update(note)
        } else {
            var note = Note(title: name, body: "")
            note.reminders = [item]
            notesStore.add(note)
        }
        dismiss()
    }
}

struct RemindersView: View {
    @EnvironmentObject var notesStore: NotesStore
    @EnvironmentObject var settings: SettingsStore
    @State var adding = false
    @State var opened: NoteTarget? = nil
    @State var blocked = false
    @State var report = ""

    private struct Row: Identifiable {
        let id: UUID
        let noteID: UUID
        let item: NoteReminder
    }

    private func rows() -> [Row] {
        var list: [Row] = []
        for note in notesStore.notes {
            for item in note.allReminders { list.append(Row(id: item.id, noteID: note.id, item: item)) }
        }
        return list.sorted { $0.item.date < $1.item.date }
    }

    var body: some View {
        let all = rows()
        NavigationStack {
            List {
                if blocked {
                    Text("Notifications are off. In LiveContainer, hold this app, open its settings, turn on Fix Local Notifications, then allow notifications.")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
                if all.isEmpty { Text("No reminders yet. Tap + to make one.").foregroundStyle(.secondary) }
                section("Overdue", all.filter { !$0.item.done && $0.item.date <= Date() })
                section("Coming up", all.filter { !$0.item.done && $0.item.date > Date() })
                section("Done", all.filter { $0.item.done })
                Section("Check notifications") {
                    Button("Test notification", systemImage: "bell.and.waves.left.and.right") {
                        report = "Checking…"
                        Task { report = await ReminderCenter.test() }
                    }
                    if !report.isEmpty {
                        Text(report).font(.footnote.monospaced()).textSelection(.enabled)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(LivingBackground())
            .navigationTitle("Date")
            .toolbar { Button("New Reminder", systemImage: "plus") { adding = true } }
            .navigationDestination(item: Binding(get: { opened?.id }, set: { if $0 == nil { opened = nil } })) { id in
                NoteDetailView(noteID: id, highlightText: opened?.excerpt)
            }
            .sheet(isPresented: $adding) { ReminderSheet() }
            .task {
                ReminderCenter.askPermission()
                let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
                blocked = status == .denied
            }
        }
    }

    @ViewBuilder
    private func section(_ name: String, _ list: [Row]) -> some View {
        if !list.isEmpty {
            Section(name) {
                ForEach(list) { row in
                    Button {
                        opened = NoteTarget(id: row.noteID, excerpt: row.item.excerpt)
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: row.item.done ? "checkmark.circle.fill" : (row.item.alarm ? "alarm.fill" : "bell.fill"))
                                .font(.title3)
                                .foregroundStyle(.white)
                                .frame(width: 44, height: 44)
                                .background(settings.theme.gradient, in: Circle())
                            VStack(alignment: .leading, spacing: 3) {
                                Text(row.item.title).font(.headline)
                                Text(row.item.date.formatted(date: .abbreviated, time: .shortened))
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .swipeActions {
                        Button("Remove") { change(row, remove: true) }.tint(.red)
                        Button(row.item.done ? "Not done" : "Done") { change(row, remove: false) }.tint(.green)
                    }
                }
            }
        }
    }

    private func change(_ row: Row, remove: Bool) {
        guard var note = notesStore.notes.first(where: { $0.id == row.noteID }) else { return }
        if let i = note.reminders.firstIndex(where: { $0.id == row.id }) {
            if remove { note.reminders.remove(at: i) } else { note.reminders[i].done.toggle() }
        } else if remove {
            note.reminderDate = nil
        } else {
            note.isReminderCompleted.toggle()
        }
        withAnimation(.snappy) { notesStore.update(note) }
    }
}
