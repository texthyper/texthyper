import SwiftUI
import TexthyperKit

/// Signing in has no password: the address gets a six-digit code by email,
/// and the code buys a token. A new address gets an account along the way.
struct SignInView: View {
    @Environment(AppModel.self) private var model

    @State private var email = ""
    @State private var code = ""
    @State private var server = ""
    @State private var isEditingServer = false
    @State private var step: Step = .email
    @State private var isBusy = false
    @State private var error: String?
    @State private var offer: FoundingOffer?
    @FocusState private var focus: Field?

    private enum Step { case email, code }
    private enum Field { case server, email, code }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                WordMark()
                    .padding(.top, 24)
                    .padding(.leading, 7)
                Text("Your library\nof good ideas.")
                    .font(.display(60))
                    .tracking(-1.5)
                    .lineHeight(.multiple(factor: 0.98))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 56)
                Text(step == .email ? "Log in or sign up with your email. We'll send you a code, no password needed." : "We sent a code to \(email). It works for ten minutes; check your spam folder if it is slow to arrive.")
                    .fontWeight(.medium)
                    .foregroundStyle(.secondary)
                    .padding(.top, 28)
                field
                    .padding(.top, 28)
                if let error {
                    Text(error)
                        .font(.subheadline)
                        .foregroundStyle(.red)
                        .padding(.top, 12)
                }
                submit
                    .padding(.top, 12)
                below
                    .font(.subheadline.weight(.medium))
                    .padding(.top, 24)
                #if DEBUG
                    if step == .email {
                        debugData
                            .padding(.top, 40)
                    }
                #endif
            }
            .frame(maxWidth: 420, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.bottom, 32)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color(.systemBackground))
        .onAppear {
            server = model.settings.serverURL.absoluteString
            email = model.settings.accountEmail ?? ""
        }
        .task(id: model.serverMode) { offer = try? await model.client.foundingOffer() }
    }

    @ViewBuilder
    private var field: some View {
        switch step {
        case .email:
            VStack(spacing: 12) {
                boxed(.email) {
                    TextField("Email address", text: $email)
                        .keyboardType(.emailAddress)
                        .textContentType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focus, equals: .email)
                        .submitLabel(.continue)
                        .onSubmit { Task { await requestCode() } }
                }
                if isEditingServer, model.serverMode == .server {
                    boxed(.server) {
                        TextField("Server", text: $server)
                            .keyboardType(.URL)
                            .textContentType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .focused($focus, equals: .server)
                            .submitLabel(.continue)
                            .onSubmit { Task { await requestCode() } }
                    }
                }
            }
        case .code:
            boxed(.code) {
                TextField("Code", text: $code)
                    .keyboardType(.numberPad)
                    .textContentType(.oneTimeCode)
                    .monospacedDigit()
                    .focused($focus, equals: .code)
                    .onChange(of: code) { _, newValue in
                        let digits = String(newValue.filter(\.isNumber).prefix(6))
                        if digits != newValue { code = digits }
                        if digits.count == 6 { Task { await signIn() } }
                    }
            }
        }
    }

    private func boxed(_ field: Field, @ViewBuilder content: () -> some View) -> some View {
        content()
            .padding(.horizontal, 16)
            .padding(.vertical, 15)
            .contentShape(.rect)
            .onTapGesture { focus = field }
            .background {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(focus == field ? Color(.label) : Color(.separator), lineWidth: focus == field ? 2 : 1)
            }
    }

    private var submit: some View {
        Button {
            Task {
                if step == .email { await requestCode() } else { await signIn() }
            }
        } label: {
            ZStack {
                Text(step == .email ? "Continue" : "Log In")
                    .fontWeight(.semibold)
                    .opacity(isBusy ? 0 : 1)
                if isBusy {
                    ProgressView().tint(.onYellow)
                }
            }
            .foregroundStyle(Color.onYellow)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(Color.brandYellow, in: .capsule)
        }
        .buttonStyle(FullColorButtonStyle())
        .disabled(!canSubmit || isBusy)
    }

    @ViewBuilder
    private var below: some View {
        switch step {
        case .email:
            VStack(alignment: .leading, spacing: 12) {
                Text("New here? The same form makes your account.\(offerText)")
                Text(agreement)
                    .foregroundStyle(.secondary)
                if !isEditingServer, model.serverMode == .server {
                    serverButton
                }
            }
        case .code:
            VStack(alignment: .leading, spacing: 16) {
                Button("Send a new code") { Task { await requestCode() } }
                Button("Use a different email") {
                    step = .email
                    code = ""
                    error = nil
                    focus = .email
                }
            }
            .disabled(isBusy)
        }
    }

    private var agreement: AttributedString {
        var text = (try? AttributedString(markdown: "By continuing, you agree to the [Terms](https://texthyper.com/terms) and [Privacy Policy](https://texthyper.com/privacy).")) ?? ""
        for run in text.runs where run.link != nil {
            text[run.range].underlineStyle = .single
        }
        return text
    }

    private var offerText: String {
        guard let offer, offer.open else { return "" }
        return " Free for the first \(offer.limit.formatted()) accounts."
    }

    /// For someone running their own server; everyone else never needs it,
    /// so it stays as quiet as a footnote.
    private var serverButton: some View {
        Button("Server: \(ServerAddress.label(for: model.settings.serverURL))") {
            isEditingServer = true
            focus = .server
        }
        .buttonStyle(.plain)
        .font(.footnote.weight(.medium))
        .foregroundStyle(.secondary)
        .padding(.vertical, 8)
        .contentShape(.rect)
    }

    #if DEBUG
        private var debugData: some View {
            @Bindable var model = model
            return VStack(alignment: .leading, spacing: 8) {
                Text("Debug builds only").font(.caption).foregroundStyle(.secondary)
                Picker("Data", selection: $model.serverMode) {
                    Text("Rails server").tag(ServerSettings.Mode.server)
                    Text("Bundled fixtures").tag(ServerSettings.Mode.fixtures)
                }
            }
        }
    #endif

    private var trimmedEmail: String {
        email.trimmingCharacters(in: .whitespaces)
    }

    private var canSubmit: Bool {
        switch step {
        case .email:
            trimmedEmail.contains("@")
        case .code:
            code.count == 6
        }
    }

    private func requestCode() async {
        guard trimmedEmail.contains("@"), !isBusy else { return }
        isBusy = true
        error = nil
        defer { isBusy = false }
        do {
            try await model.requestLoginCode(email: trimmedEmail, server: server)
            server = model.settings.serverURL.absoluteString
            step = .code
            code = ""
            focus = .code
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func signIn() async {
        guard canSubmit, !isBusy else { return }
        isBusy = true
        error = nil
        defer { isBusy = false }
        do {
            try await model.signIn(email: trimmedEmail, code: code)
        } catch {
            self.error = error.localizedDescription
            code = ""
            focus = .code
        }
    }
}

/// Stays yellow while there is nothing to submit yet, as on the web.
private struct FullColorButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}
