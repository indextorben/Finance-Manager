import SwiftUI
import UniformTypeIdentifiers

private struct SimpleList<Item: Decodable & Sendable & Identifiable, Row: View>: View {
    @Environment(AppModel.self) private var app
    var eyebrow: String?
    var subtitle: String?
    let title: String
    let emptyTitle: String
    let icon: String
    @State var list: RemoteList<Item>
    @ViewBuilder let row: (Item) -> Row

    var body: some View {
        List {
            PageHeader(eyebrow: eyebrow, title: title, subtitle: subtitle).plainRow()
            if let error = list.error { Label(error, systemImage: "wifi.exclamationmark").foregroundStyle(Theme.muted).plainRow() }
            ForEach(list.items) { item in row(item).accessibilityElement(children: .combine).cardRow() }
        }
        .themedCards()
        .overlay { if list.hasLoaded && list.items.isEmpty { ContentUnavailableView(emptyTitle, systemImage: icon) } }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await list.load(using: app.apiClient) }
        .task { await list.load(using: app.apiClient) }
    }
}

private struct TwoLines: View {
    let title: String
    let detail: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).foregroundStyle(Theme.text)
            if !detail.isEmpty { Text(detail).font(.footnote).foregroundStyle(Theme.muted) }
        }
    }
}

struct AuditView: View {
    var body: some View {
        SimpleList(subtitle: "Wer hat wann was geändert.", title: "Verlauf & Audit-Log", emptyTitle: "Keine Einträge", icon: "clock.arrow.circlepath",
                   list: RemoteList<AuditEntry>(path: "audit")) { entry in
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(entry.action).font(.system(.subheadline, design: .monospaced).weight(.semibold))
                        .foregroundStyle(Color(light: 0xD63384, dark: 0xF06EAA))
                    Spacer()
                    Text(entry.when).font(.footnote).foregroundStyle(Theme.muted)
                }
                Text(["Benutzer: " + (entry.userName ?? "—"), "Objekt: " + (entry.entityType ?? "—")].joined(separator: " · "))
                    .font(.footnote).foregroundStyle(Theme.muted)
                if let ip = entry.ip { Text("IP: " + ip).font(.caption).foregroundStyle(Theme.muted) }
            }
        }
    }
}

struct UsersView: View {
    @Environment(AppModel.self) private var app
    @State private var list = RemoteList<UserInfo>(path: "users")
    @State private var adding = false
    @State private var message: String?

    var body: some View {
        List {
            PageHeader(eyebrow: "Administration", title: "Benutzerverwaltung", subtitle: nil).plainRow()
            Button { adding = true } label: { Label("Benutzer", systemImage: "plus") }
                .buttonStyle(CompactPrimaryButtonStyle()).frame(maxWidth: .infinity, alignment: .leading).plainRow()
            if let error = list.error { Label(error, systemImage: "wifi.exclamationmark").foregroundStyle(Theme.muted).plainRow() }
            ForEach(list.items) { user in
                VStack(alignment: .leading, spacing: 6) {
                    Text(user.name).font(.headline).foregroundStyle(Theme.text)
                    Text(user.email).font(.subheadline).foregroundStyle(Theme.muted)
                    Text("Login: " + user.username).font(.subheadline).foregroundStyle(Theme.muted)
                    HStack(spacing: 6) {
                        Badge(text: user.role == "ADMIN" ? "Administrator" : "Benutzer", color: user.role == "ADMIN" ? Theme.accent : Theme.muted)
                        Badge(text: user.active ? "Aktiv" : "Deaktiviert", color: user.active ? Theme.positive : Theme.negative)
                    }
                    Button { toggle(user) } label: { Label("Status ändern", systemImage: "arrow.triangle.2.circlepath") }
                        .buttonStyle(OutlineButtonStyle(tint: Theme.muted)).padding(.top, 4)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardRow()
            }
        }
        .themedCards()
        .overlay { if list.hasLoaded && list.items.isEmpty { ContentUnavailableView("Keine Benutzer", systemImage: "person.2") } }
        .navigationTitle("Benutzerverwaltung")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("Benutzer anlegen", systemImage: "plus") { adding = true } }
        .sheet(isPresented: $adding) { UserFormView { await list.load(using: app.apiClient) } }
        .alert("Benutzerverwaltung", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(message ?? "") }
        .refreshable { await list.load(using: app.apiClient) }
        .task { await list.load(using: app.apiClient) }
    }

    private func toggle(_ user: UserInfo) {
        Task {
            do { try await app.apiClient?.write("users/\(user.id)/toggle", method: "POST") }
            catch { message = error.localizedDescription }
            await list.load(using: app.apiClient)
        }
    }
}

/// „Benutzer erstellen“ wie das Modal der Web-App.
struct UserFormView: View {
    @Environment(AppModel.self) private var app
    let onSaved: () async -> Void
    @State private var name = ""
    @State private var username = ""
    @State private var email = ""
    @State private var password = ""
    @State private var role = "USER"

    var body: some View {
        FormScaffold(title: "Benutzer erstellen",
                     canSave: !name.isEmpty && !username.isEmpty && email.contains("@") && password.count >= 12, save: save) {
            Section {
                TextField("Name", text: $name)
                TextField("Benutzername", text: $username).textInputAutocapitalization(.never).autocorrectionDisabled()
                TextField("E-Mail", text: $email).keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                SecureField("Initialpasswort (mind. 12 Zeichen)", text: $password)
                Picker("Rolle", selection: $role) {
                    Text("Benutzer").tag("USER")
                    Text("Administrator").tag("ADMIN")
                }
            }
        }
    }

    private struct Payload: Encodable, Sendable { let name, username, email, password, role: String }

    private func save() async throws {
        guard let client = app.apiClient else { throw APIError.unreachable("Nicht angemeldet.") }
        try await client.write("users", method: "POST",
                               body: Payload(name: name, username: username, email: email, password: password, role: role))
        await onSaved()
    }
}

struct MasterDataView: View {
    @Environment(AppModel.self) private var app
    let kind: String
    let title: String
    let icon: String
    @State private var list = RemoteList<MasterItem>(path: "")
    @State private var adding = false

    var body: some View {
        List {
            PageHeader(eyebrow: "Stammdaten", title: title, subtitle: "Stammdaten verwalten.").plainRow()
            Button { adding = true } label: { Label("Neu", systemImage: "plus") }
                .buttonStyle(CompactPrimaryButtonStyle()).frame(maxWidth: .infinity, alignment: .leading).plainRow()
            if let error = list.error { Label(error, systemImage: "wifi.exclamationmark").foregroundStyle(Theme.muted).plainRow() }
            ForEach(list.items) { item in
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.name).font(.headline).foregroundStyle(Theme.text)
                    if kind != "projects" {
                        masterLine("Firma", item.company)
                        masterLine("E-Mail", item.email)
                        masterLine("Telefon", item.phone)
                    } else {
                        masterLine("Beschreibung", item.description)
                    }
                    if item.archived != true {
                        Button { remove(item) } label: { Label(kind == "projects" ? "Archivieren" : "Löschen", systemImage: kind == "projects" ? "archivebox" : "trash") }
                            .buttonStyle(OutlineButtonStyle(tint: kind == "projects" ? Theme.muted : Theme.negative))
                            .padding(.top, 6)
                    } else {
                        Badge(text: "archiviert")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .opacity(item.archived == true ? 0.6 : 1)
                .cardRow()
            }
        }
        .themedCards()
        .overlay { if list.hasLoaded && list.items.isEmpty { ContentUnavailableView("Keine Einträge", systemImage: icon) } }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("Neu", systemImage: "plus") { adding = true } }
        .sheet(isPresented: $adding) { MasterFormView(kind: kind, title: title) { await reload() } }
        .refreshable { await reload() }
        .task { await reload() }
    }

    private func masterLine(_ label: String, _ value: String?) -> some View {
        Text("\(label): \(value.flatMap { $0.isEmpty ? nil : $0 } ?? "—")").font(.subheadline).foregroundStyle(Theme.muted)
    }

    private func remove(_ item: MasterItem) {
        Task {
            try? await app.apiClient?.write("master/\(kind)/\(item.id)", method: "DELETE")
            await reload()
        }
    }

    private func reload() async {
        await list.load(using: app.apiClient, path: "master/\(kind)")
    }
}

struct ImportsView: View {
    @Environment(AppModel.self) private var app
    @State private var list = RemoteList<ImportInfo>(path: "imports")
    @State private var choosing = false
    @State private var report: ImportReport?
    @State private var message: String?
    @State private var isBusy = false

    var body: some View {
        List {
            PageHeader(eyebrow: nil, title: "CSV-Import",
                       subtitle: "Sicherer Basisimport mit Validierung und Duplikatprüfung.").plainRow()
            VStack(alignment: .leading, spacing: 12) {
                Text("CSV-Datei mit den Spalten date, type (income/expense), description und gross_amount; optional scope. Gleiche Buchungen werden übersprungen.")
                    .font(.footnote).foregroundStyle(Theme.muted)
                Button { choosing = true } label: {
                    HStack { Text("Prüfen & importieren"); if isBusy { ProgressView().tint(.white) } }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(isBusy)
            }
            .cardRow()
            if let message { Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.negative).plainRow() }
            if let report {
                VStack(alignment: .leading, spacing: 6) {
                    PanelHeading(title: "Ergebnis")
                    LabeledContent("Importiert", value: "\(report.imported)")
                    LabeledContent("Duplikate übersprungen", value: "\(report.duplicates)")
                    LabeledContent("Fehlerhafte Zeilen", value: "\(report.errorCount)")
                    ForEach(report.errors) { Text("Zeile \($0.row): \($0.error)").font(.footnote).foregroundStyle(Theme.negative) }
                }
                .cardRow()
            }
            if !list.items.isEmpty { PanelHeading(title: "Frühere Importe").plainRow() }
            ForEach(list.items) { item in
                TwoLines(title: item.filename ?? "Import", detail: [Day.display(item.created), item.status].joined(separator: " · "))
                    .accessibilityElement(children: .combine)
                    .cardRow()
            }
        }
        .themedCards()
        .navigationTitle("CSV-Import")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.commaSeparatedText, .plainText]) { result in
            guard case .success(let url) = result else { return }
            Task { await run(url) }
        }
        .refreshable { await list.load(using: app.apiClient) }
        .task { await list.load(using: app.apiClient) }
    }

    private func run(_ url: URL) async {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let text = try? String(contentsOf: url, encoding: .utf8) else {
            message = "Die Datei konnte nicht als UTF-8-Text gelesen werden."
            return
        }
        guard let client = app.apiClient else { return }
        isBusy = true
        message = nil
        defer { isBusy = false }
        do {
            report = try await client.importCSV(text, filename: url.lastPathComponent)
            await list.load(using: app.apiClient)
            await app.refresh()
        } catch { message = error.localizedDescription }
    }
}

struct AccountView: View {
    @Environment(AppModel.self) private var app
    @State private var profile: AccountProfile?
    @State private var error: String?
    @State private var confirmSignOut = false
    @State private var editing = false
    @State private var changingPassword = false

    var body: some View {
        List {
            PageHeader(eyebrow: nil, title: "Mein Konto", subtitle: nil).plainRow()
            if let error { Label(error, systemImage: "wifi.exclamationmark").foregroundStyle(Theme.muted).plainRow() }
            if let profile {
                VStack(alignment: .leading, spacing: 10) {
                    PanelHeading(title: "Profil")
                    LabeledContent("Name", value: profile.name)
                    LabeledContent("Benutzername", value: profile.username)
                    LabeledContent("E-Mail", value: profile.email)
                    LabeledContent("Rolle", value: profile.isAdmin ? "Administrator" : "Benutzer")
                    LabeledContent("Währung", value: profile.currency)
                    LabeledContent("Darstellung (Web)", value: profile.themeTitle)
                    Button("Profil bearbeiten") { editing = true }
                        .buttonStyle(PrimaryButtonStyle()).padding(.top, 6)
                }
                .cardRow()
                VStack(alignment: .leading, spacing: 6) {
                    PanelHeading(title: "Passwort ändern")
                    Text("Mindestens 12 Zeichen. Das aktuelle Passwort ist nötig.").font(.footnote).foregroundStyle(Theme.muted)
                    Button("Passwort ändern") { changingPassword = true }
                        .buttonStyle(PrimaryButtonStyle()).padding(.top, 6)
                }
                .cardRow()
            }
            Button(role: .destructive) { confirmSignOut = true } label: { Label("Abmelden", systemImage: "rectangle.portrait.and.arrow.right") }
                .buttonStyle(OutlineButtonStyle(tint: Theme.negative)).plainRow()
        }
        .themedCards()
        .sheet(isPresented: $changingPassword) { PasswordFormView() }
        .navigationTitle("Mein Konto")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { if profile != nil { Button("Bearbeiten") { editing = true } } }
        .sheet(isPresented: $editing) {
            if let profile { ProfileFormView(profile: profile) { await load() } }
        }
        .confirmationDialog("Wirklich abmelden?", isPresented: $confirmSignOut, titleVisibility: .visible) {
            Button("Abmelden", role: .destructive) { Task { await app.signOut() } }
        } message: {
            Text(app.outbox.isEmpty ? "Danach ist eine neue Anmeldung nötig."
                 : "\(app.outbox.count) noch nicht übertragene Buchungen gehen dabei verloren.")
        }
        .task { await load() }
    }

    private func load() async {
        guard let client = app.apiClient else { return }
        do { profile = try await client.get("account", as: AccountProfile.self); error = nil }
        catch { self.error = error.localizedDescription }
    }
}

struct UpdatesView: View {
    @Environment(AppModel.self) private var app
    @State private var status: UpdateStatus?
    @State private var error: String?
    @State private var checking = false

    var body: some View {
        List {
            PageHeader(eyebrow: "Administration", title: "Updates", subtitle: "Automatische Prüfung des GitHub-Repositories.").plainRow()
            InfoNote(text: "Die App prüft automatisch, installiert Updates aber nicht unbeaufsichtigt.").plainRow()
            Button { Task { await load(refresh: true) } } label: { Label("Jetzt prüfen", systemImage: "arrow.clockwise") }
                .buttonStyle(CompactPrimaryButtonStyle()).disabled(checking)
                .frame(maxWidth: .infinity, alignment: .leading).plainRow()
            if let error { Label(error, systemImage: "wifi.exclamationmark").foregroundStyle(Theme.muted).plainRow() }
            if let status {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 12) {
                        IconTile(systemName: "icloud.and.arrow.down", size: 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Status").font(.footnote).foregroundStyle(Theme.muted)
                            Text(status.title).font(.title3.weight(.bold))
                                .foregroundStyle(status.error == nil ? Theme.text : Theme.negative)
                        }
                    }
                    if let message = status.error {
                        Text(message).foregroundStyle(Theme.negative).padding(12).frame(maxWidth: .infinity, alignment: .leading)
                            .background(Theme.negative.opacity(0.12), in: RoundedRectangle(cornerRadius: Theme.controlRadius))
                    }
                    updateLine("Repository", status.repo ?? "–")
                    updateLine("Branch", status.branch ?? "–")
                    updateLine("Installierter Commit", status.currentCommit.map { String($0.prefix(7)) } ?? "unbekannt")
                    updateLine("Neuester Commit", status.latestCommit.map { String($0.prefix(7)) } ?? "–")
                    if let message = status.latestMessage { Text(message).font(.footnote).foregroundStyle(Theme.muted) }
                    if let checked = status.checkedAt { updateLine("Letzte Prüfung", checkedText(checked)) }
                }
                .cardRow()
                VStack(alignment: .leading, spacing: 10) {
                    Label("Sicher aktualisieren", systemImage: "checkmark.shield").font(.headline).foregroundStyle(Theme.text)
                    Text("Die App prüft automatisch, installiert Updates aber nicht unbeaufsichtigt. So werden lokale Änderungen und laufende Container nicht beschädigt.")
                        .font(.subheadline).foregroundStyle(Theme.muted)
                    Text("Im Projektordner ausführen:").font(.subheadline).foregroundStyle(Theme.text)
                    Text("git pull --ff-only origin \(status.branch ?? "main")\ndocker compose up -d --build")
                        .font(.system(.footnote, design: .monospaced)).foregroundStyle(Theme.text).textSelection(.enabled)
                        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.controlRadius))
                        .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius).stroke(Theme.border, lineWidth: 1))
                }
                .cardRow()
            }
        }
        .themedCards()
        .navigationTitle("Updates")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await load() }
        .task { await load() }
    }

    private func updateLine(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
            Text(value).font(.subheadline).foregroundStyle(Theme.muted)
        }
    }

    private func checkedText(_ iso: String) -> String {
        let parser = ISO8601DateFormatter()
        parser.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard let date = parser.date(from: iso) ?? ISO8601DateFormatter().date(from: iso) else { return iso }
        return date.formatted(.dateTime.day().month().year().hour().minute().locale(Locale(identifier: "de_DE")))
    }

    private func load(refresh: Bool = false) async {
        guard let client = app.apiClient else { return }
        checking = true
        defer { checking = false }
        do { status = try await client.get(refresh ? "updates?refresh=1" : "updates", as: UpdateStatus.self); error = nil }
        catch { self.error = error.localizedDescription }
    }
}

/// „Passwort ändern“ wie das Formular der Web-App.
struct PasswordFormView: View {
    @Environment(AppModel.self) private var app
    @State private var current = ""
    @State private var new = ""
    @State private var confirm = ""

    var body: some View {
        FormScaffold(title: "Passwort ändern",
                     canSave: !current.isEmpty && new.count >= 12 && new == confirm, save: save) {
            Section {
                SecureField("Aktuelles Passwort", text: $current).textContentType(.password)
                SecureField("Neues Passwort", text: $new).textContentType(.newPassword)
                SecureField("Neues Passwort bestätigen", text: $confirm).textContentType(.newPassword)
            } footer: {
                Text(new.isEmpty || new.count >= 12 ? "Mindestens 12 Zeichen."
                     : "Noch \(12 - new.count) Zeichen bis zum Minimum.")
            }
            if !confirm.isEmpty && new != confirm {
                Section { Label("Die neuen Passwörter stimmen nicht überein.", systemImage: "exclamationmark.triangle").foregroundStyle(Theme.negative) }
            }
        }
    }

    private struct Payload: Encodable, Sendable { let currentPassword, newPassword: String }

    private func save() async throws {
        guard let client = app.apiClient else { throw APIError.unreachable("Nicht angemeldet.") }
        try await client.write("account/password", method: "POST", body: Payload(currentPassword: current, newPassword: new))
    }
}
