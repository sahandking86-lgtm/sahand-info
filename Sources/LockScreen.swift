import SwiftUI

struct LockView: View {
    @EnvironmentObject var settings: SettingsStore
    @Binding var unlocked: Bool
    @State var password = ""
    @State var again = ""
    @State var error = ""
    @State var showText = false
    @State var busy = false
    @State var opened = false
    @State var appeared = false
    @State var spin = false
    @State var shakes = 0
    let isNew = !Vault.isSetUp

    var body: some View {
        ZStack {
            LivingBackground()
            VStack(spacing: 18) {
                emblem
                Text(isNew ? "Make a password" : (opened ? "Welcome back" : "Sahand Info"))
                    .font(.system(.title, design: .serif, weight: .bold))
                    .contentTransition(.opacity)
                field("Password", $password)
                if isNew {
                    field("Type it again", $again)
                    Text("If you forget this password, your notes are gone forever.")
                        .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                if !error.isEmpty {
                    Text(error).font(.footnote.weight(.semibold)).foregroundStyle(.red)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
                Button(action: submit) {
                    HStack(spacing: 10) {
                        if busy { ProgressView().tint(.white) }
                        Text(isNew ? "Lock my notes" : "Unlock").font(.headline)
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(settings.theme.gradient, in: Capsule())
                    .shadow(color: settings.theme.endColor.opacity(0.5), radius: 14, y: 6)
                }
                .buttonStyle(.plain)
                .disabled(password.isEmpty || busy)
                .opacity(password.isEmpty ? 0.55 : 1)
                .animation(.easeOut(duration: 0.2), value: password.isEmpty)
            }
            .padding(28)
            .frame(maxWidth: 380)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 32, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 32, style: .continuous).strokeBorder(.white.opacity(0.2)))
            .keyframeAnimator(initialValue: 0.0, trigger: shakes) { content, x in
                content.offset(x: x)
            } keyframes: { _ in
                LinearKeyframe(14, duration: 0.07)
                LinearKeyframe(-12, duration: 0.07)
                LinearKeyframe(8, duration: 0.07)
                LinearKeyframe(0, duration: 0.07)
            }
            .scaleEffect(appeared ? (opened ? 1.04 : 1) : 0.85)
            .opacity(appeared ? 1 : 0)
            .padding(20)
        }
        .sensoryFeedback(.error, trigger: shakes)
        .onAppear {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.7)) { appeared = true }
            withAnimation(.linear(duration: 9).repeatForever(autoreverses: false)) { spin = true }
        }
    }

    private var emblem: some View {
        ZStack {
            Circle()
                .strokeBorder(settings.theme.gradient, style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [2, 12]))
                .frame(width: 128, height: 128)
                .rotationEffect(.degrees(spin ? 360 : 0))
            Circle()
                .trim(from: 0, to: opened ? 1 : 0.65)
                .stroke(settings.theme.gradient, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .frame(width: 104, height: 104)
                .rotationEffect(.degrees(spin ? -360 : 0))
            Image(systemName: opened ? "lock.open.fill" : "lock.fill")
                .font(.system(size: 42, weight: .semibold))
                .foregroundStyle(.white)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 82, height: 82)
                .background(settings.theme.gradient, in: Circle())
                .shadow(color: settings.theme.endColor.opacity(0.6), radius: opened ? 30 : 14)
                .scaleEffect(opened ? 1.15 : 1)
        }
    }

    private func field(_ name: String, _ text: Binding<String>) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "key.fill").foregroundStyle(settings.theme.endColor)
            Group {
                if showText { TextField(name, text: text) } else { SecureField(name, text: text) }
            }
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .onSubmit { if !isNew { submit() } }
            Button { showText.toggle() } label: {
                Image(systemName: showText ? "eye.slash" : "eye").foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 18)
        .frame(height: 52)
        .background(Color(.systemBackground).opacity(0.75), in: Capsule())
        .overlay(Capsule().strokeBorder(settings.theme.gradient, lineWidth: text.wrappedValue.isEmpty ? 0.8 : 2))
    }

    private func fail(_ message: String) {
        withAnimation { error = message }
        shakes += 1
    }

    private func submit() {
        guard !busy, !password.isEmpty else { return }
        if isNew {
            guard password.count >= 6 else { fail("Use at least 6 characters."); return }
            guard password == again else { fail("The two passwords don't match."); return }
        }
        busy = true
        Task {
            try? await Task.sleep(for: .milliseconds(80)) // lets the spinner appear
            let ok: Bool = isNew ? Vault.create(password) : Vault.unlock(password)
            busy = false
            guard ok else { fail("Wrong password."); return }
            error = ""
            withAnimation(.spring(response: 0.45, dampingFraction: 0.55)) { opened = true }
            try? await Task.sleep(for: .milliseconds(700))
            withAnimation(.easeInOut(duration: 0.35)) { unlocked = true }
        }
    }
}
