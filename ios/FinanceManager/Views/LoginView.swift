import SwiftUI

struct LoginView: View {
    @Environment(AppModel.self) private var model
    @State private var server = ""
    @State private var user = ""
    @State private var password = ""
    @State private var error: String?
    @State private var isBusy = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("z. B. raspberrypi.local", text: $server)
                        .keyboardType(.URL)
                        .textContentType(.URL)
                        .accessibilityIdentifier("login.server")
                } header: {
                    Text("Adresse des Raspberry Pi")
                } footer: {
                    Text("Ohne Angabe wird Port 8767 verwendet. Fragt iOS nach dem lokalen Netzwerk, erlaube es und tippe erneut auf Anmelden.")
                }
                Section {
                    TextField("Benutzername oder E-Mail", text: $user)
                        .textContentType(.username)
                        .accessibilityIdentifier("login.user")
                    SecureField("Passwort", text: $password)
                        .textContentType(.password)
                        .accessibilityIdentifier("login.password")
                } header: {
                    Text("Zugang wie in der Web-App")
                } footer: {
                    Text("Nur einmal nötig. Das Passwort wird nicht gespeichert.")
                }
                if let error {
                    Section { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.negative) }
                }
                Section {
                    Button(action: submit) {
                        HStack {
                            Text("Anmelden")
                            if isBusy { ProgressView().tint(.white) }
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .disabled(isBusy || server.isEmpty || user.isEmpty || password.isEmpty)
                    .accessibilityIdentifier("login.submit")
                }
            }
            .themedList()
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .navigationTitle("Verbinden")
            .onAppear { if server.isEmpty { server = model.serverAddress } }
        }
    }

    private func submit() {
        isBusy = true
        error = nil
        Task {
            do { try await model.signIn(server: server, user: user, password: password) }
            catch { self.error = error.localizedDescription }
            isBusy = false
        }
    }
}
