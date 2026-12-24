import SwiftUI
import CryptoKit
import CommonCrypto

/// Keeps notes, folders and tags encrypted on the device (AES-GCM, key made from your password).
/// The password is never saved.
enum Vault {
    private static let saltKey = "sahand_info_vault_salt"
    private static let checkKey = "sahand_info_vault_check"
    private static let magic = Data("SHND1".utf8)
    private static let names = ["sahand_info_notes_v1", "sahand_info_folders_v1", "sahand_info_tags_v1"]
    private static var key: SymmetricKey?
    private static var password = ""
    private static var store: UserDefaults { .standard }

    static func check(_ attempt: String) -> Bool { !password.isEmpty && attempt == password }

    static var isSetUp: Bool { store.data(forKey: checkKey) != nil }

    private static func derive(_ password: String, _ salt: Data) -> SymmetricKey? {
        let s = [UInt8](salt)
        var out = [UInt8](repeating: 0, count: 32)
        let status = CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), password, password.utf8.count, s, s.count,
                                          CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), 600_000, &out, 32)
        return status == 0 ? SymmetricKey(data: Data(out)) : nil
    }

    private static func seal(_ data: Data) -> Data? {
        guard let key else { return nil }
        return try? AES.GCM.seal(data, using: key).combined
    }

    private static func open(_ data: Data, _ key: SymmetricKey?) -> Data? {
        guard let key, let box = try? AES.GCM.SealedBox(combined: data) else { return nil }
        return try? AES.GCM.open(box, using: key)
    }

    static func exists(_ name: String) -> Bool {
        store.object(forKey: name + "_enc") != nil || store.object(forKey: name) != nil
    }

    static func read(_ name: String) -> Data? {
        if let sealed = store.data(forKey: name + "_enc") { return open(sealed, key) }
        return store.data(forKey: name)
    }

    /// Never writes readable data. The plain copy is removed only after the locked one opens correctly.
    static func write(_ data: Data, _ name: String) {
        guard let sealed = seal(data), open(sealed, key) == data else { return }
        if let old = store.data(forKey: name + "_enc"), open(old, key) == nil {
            store.set(old, forKey: name + "_damaged")
        }
        store.set(sealed, forKey: name + "_enc")
        store.removeObject(forKey: name)
    }

    static func create(_ new: String) -> Bool {
        let salt = Data((0..<16).map { _ in UInt8.random(in: 0...255) })
        guard let made = derive(new, salt) else { return false }
        key = made
        password = new
        guard let check = seal(magic) else { return false }
        store.set(salt, forKey: saltKey)
        store.set(check, forKey: checkKey)
        for name in names {
            if let plain = store.data(forKey: name) { write(plain, name) }
        }
        lockOldFiles()
        return true
    }

    static func unlock(_ attempt: String) -> Bool {
        guard let salt = store.data(forKey: saltKey), let check = store.data(forKey: checkKey),
              let made = derive(attempt, salt), open(check, made) == magic else { return false }
        key = made
        password = attempt
        return true
    }

    /// A locked file: marker, salt, then the encrypted notes.
    static func backup(_ data: Data) -> Data? {
        guard let salt = store.data(forKey: saltKey), let sealed = seal(data) else { return nil }
        var file: Data = magic
        file.append(salt)
        file.append(sealed)
        return file
    }

    /// Opens a locked file made with the same password. Old unlocked backups pass through.
    static func openBackup(_ data: Data) -> Data? {
        guard data.starts(with: magic) else { return data }
        let salt = Data(data.dropFirst(magic.count).prefix(16))
        let body = Data(data.dropFirst(magic.count + 16))
        let fileKey = salt == store.data(forKey: saltKey) ? key : derive(password, salt)
        return open(body, fileKey)
    }

    /// Encrypts readable copies made by earlier versions and clears temporary exports.
    private static func lockOldFiles() {
        let files = FileManager.default
        let folders = [files.urls(for: .documentDirectory, in: .userDomainMask)[0], files.temporaryDirectory]
        for folder in folders {
            for url in (try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
            where url.lastPathComponent.hasPrefix("SahandInfo") && url.pathExtension == "json" {
                if let data = try? Data(contentsOf: url), !data.starts(with: magic), let locked = backup(data) {
                    try? locked.write(to: url, options: .atomic)
                }
            }
        }
    }
}

struct LockView: View {
    @EnvironmentObject var settings: SettingsStore
    @Binding var unlocked: Bool
    @State private var password = ""
    @State private var again = ""
    @State private var error = ""
    private let isNew = !Vault.isSetUp

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "lock.fill")
                .font(.system(size: 56))
                .foregroundStyle(settings.theme.gradient)
            Text(isNew ? "Make a password" : "Sahand Info is locked")
                .font(.title2.weight(.bold))
                .fontDesign(.serif)
            SecureField("Password", text: $password)
                .textFieldStyle(.roundedBorder)
                .onSubmit { if !isNew { submit() } }
            if isNew {
                SecureField("Type it again", text: $again)
                    .textFieldStyle(.roundedBorder)
                Text("If you forget this password, your notes are gone forever. Nobody can reset it.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            if !error.isEmpty {
                Text(error).font(.footnote).foregroundStyle(.red)
            }
            Button(isNew ? "Lock my notes" : "Unlock") { submit() }
                .buttonStyle(.borderedProminent)
                .tint(settings.theme.endColor)
                .disabled(password.isEmpty)
        }
        .frame(maxWidth: 360)
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LivingBackground())
    }

    private func submit() {
        if isNew {
            guard password.count >= 6 else { error = "Use at least 6 characters."; return }
            guard password == again else { error = "The two passwords don't match."; return }
            unlocked = Vault.create(password)
        } else {
            unlocked = Vault.unlock(password)
        }
        if !unlocked { error = "Wrong password." }
    }
}

/// Shows the lock first. Notes are only loaded after the password.
struct RootView: View {
    @EnvironmentObject var settings: SettingsStore
    @Environment(\.scenePhase) var phase
    @State var unlocked = false

    var body: some View {
        ZStack {
            if unlocked {
                UnlockedView()
            } else {
                LockView(unlocked: $unlocked)
            }
            if unlocked && phase != .active {
                Color(.systemBackground).ignoresSafeArea()
                    .overlay(Image(systemName: "lock.fill").font(.largeTitle))
            }
        }
        .onChange(of: phase) { _, new in
            if new == .background {
                UserDefaults.standard.removeObject(forKey: "sahand_info_ask_folder")
                unlocked = false
            }
        }
    }
}

struct UnlockedView: View {
    @StateObject private var notesStore = NotesStore()

    var body: some View {
        ContentView().environmentObject(notesStore)
    }
}

/// Asks for the app password before any note is deleted.
struct DeletePassword: ViewModifier {
    @Binding var ids: [UUID]?
    var onDeleted: () -> Void
    @EnvironmentObject var notesStore: NotesStore
    @State var typed = ""
    @State var wrong = false

    func body(content: Content) -> some View {
        content
            .alert("Password to delete", isPresented: Binding(get: { ids != nil }, set: { if !$0 { ids = nil } }),
                   presenting: ids) { list in
                SecureField("Password", text: $typed)
                Button("Delete", role: .destructive) {
                    if Vault.check(typed) {
                        notesStore.delete(ids: list)
                        onDeleted()
                    } else {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { wrong = true }
                    }
                    typed = ""
                }
                Button("Cancel", role: .cancel) { typed = "" }
            } message: { _ in
                Text("This can't be undone.")
            }
            .alert("Wrong password. Nothing was deleted.", isPresented: $wrong) {
                Button("OK", role: .cancel) {}
            }
    }
}

extension View {
    func deleteNeedsPassword(_ ids: Binding<[UUID]?>, onDeleted: @escaping () -> Void = {}) -> some View {
        modifier(DeletePassword(ids: ids, onDeleted: onDeleted))
    }
}
