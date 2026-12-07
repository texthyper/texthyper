import SwiftUI

struct DeleteAccountView: View {
    @Environment(AppModel.self) private var model
    let email: String
    let onDeleted: () -> Void
    @State private var codeSent = false
    @State private var code = ""
    @State private var confirming = false
    @State private var isWorking = false
    @State private var error: String?

    private var digits: String {
        code.filter(\.isNumber)
    }

    var body: some View {
        Form {
            Section {
                Text("Deletes your account and everything in it: every article, highlight, note, folder and tag. All your devices are signed out. There is no undo.")
            }

            if codeSent {
                Section {
                    TextField("Code", text: $code)
                        .textContentType(.oneTimeCode)
                        .keyboardType(.numberPad)
                        .disabled(isWorking)
                } footer: {
                    Text("Enter the code we sent to \(email).")
                }

                Section {
                    Button(role: .destructive) {
                        confirming = true
                    } label: {
                        HStack {
                            Text("Delete Account")
                            if isWorking {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(digits.count != 6 || isWorking)
                    Button("Send a New Code") {
                        Task { await sendCode() }
                    }
                    .disabled(isWorking)
                }
            } else {
                Section {
                    Button {
                        Task { await sendCode() }
                    } label: {
                        HStack {
                            Text("Email Me a Code")
                            if isWorking {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(isWorking)
                } footer: {
                    Text("To make sure it's you, we email a code to \(email).")
                }
            }

            if let error {
                Section {
                    Text(error).foregroundStyle(.red)
                }
            }
        }
        .navigationTitle("Delete Account")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Delete your account and everything in it?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Delete Account", role: .destructive) {
                Task { await delete() }
            }
        }
    }

    private func sendCode() async {
        await run {
            try await model.requestDeletionCode()
            code = ""
            codeSent = true
        }
    }

    private func delete() async {
        await run {
            try await model.deleteAccount(code: digits)
            onDeleted()
        }
    }

    private func run(_ action: () async throws -> Void) async {
        isWorking = true
        error = nil
        do {
            try await action()
        } catch {
            self.error = error.localizedDescription
        }
        isWorking = false
    }
}
