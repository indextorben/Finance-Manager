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
            TwoLines(title: entry.action,
                     detail: [entry.when, entry.userName, entry.entityType, entry.ip].compactMap { $0 }.joined(separator: " · "))
        }
    }
}

struct UsersView: View {
    var body: some View {
        SimpleList(eyebrow: "Administration", title: "Benutzerverwaltung", emptyTitle: "Keine Benutzer", icon: "person.2",
                   list: RemoteList<UserInfo>(path: "users")) { user in
            TwoLines(title: user.name,
                     detail: [user.username, user.email, user.role == "ADMIN" ? "Administrator" : "Benutzer",
                              user.active ? nil : "deaktiviert"].compactMap { $0 }.joined(separator: " · "))
                .opacity(user.active ? 1 : 0.6)
        }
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
            PageHeader(eyebrow: "Stammdaten", title: title, subtitle: nil).plainRow()
            if let error = list.error { Label(error, systemImage: "wifi.exclamationmark").foregroundStyle(Theme.muted).plainRow() }
            ForEach(list.items) { item in
                TwoLines(title: item.name, detail: item.detail)
                    .opacity(item.archived == true ? 0.6 : 1)
                    .accessibilityElement(children: .combine)
                    .cardRow()
                    .swipeActions {
                        if item.archived != true {
                            Button(kind == "projects" ? "Archivieren" : "Löschen", role: .destructive) {
                                Task {
                                    try? await app.apiClient?.write("master/\(kind)/\(item.id)", method: "DELETE")
                                    await reload()
                                }
                            }
                        }
                    }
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
            Section {
                Text("CSV-Datei mit den Spalten date, type (income/expense), description und gross_amount; optional scope. Gleiche Buchungen werden übersprungen.")
                    .font(.footnote).foregroundStyle(Theme.muted)
                Button { choosing = true } label: { Label("CSV-Datei wählen", systemImage: "square.and.arrow.down") }
                    .disabled(isBusy)
            }
            if let message { Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.negative) }
            if let report {
                Section("Ergebnis") {
                    LabeledContent("Importiert", value: "\(report.imported)")
                    LabeledContent("Duplikate übersprungen", value: "\(report.duplicates)")
                    LabeledContent("Fehlerhafte Zeilen", value: "\(report.errorCount)")
                    ForEach(report.errors) { Text("Zeile \($0.row): \($0.error)").font(.footnote).foregroundStyle(Theme.negative) }
                }
            }
            Section("Frühere Importe") {
                ForEach(list.items) { item in
                    TwoLines(title: item.filename ?? "Import", detail: [Day.display(item.created), item.status].joined(separator: " · "))
                        .accessibilityElement(children: .combine)
                }
            }
        }
        .themedList()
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

    var body: some View {
        List {
            PageHeader(eyebrow: nil, title: "Mein Konto", subtitle: nil).plainRow()
            if let error { Label(error, systemImage: "wifi.exclamationmark").foregroundStyle(Theme.muted) }
            if let profile {
                Section("Profil") {
                    LabeledContent("Name", value: profile.name)
                    LabeledContent("Benutzername", value: profile.username)
                    LabeledContent("E-Mail", value: profile.email)
                    LabeledContent("Rolle", value: profile.isAdmin ? "Administrator" : "Benutzer")
                    LabeledContent("Währung", value: profile.currency)
                    LabeledContent("Darstellung (Web)", value: profile.themeTitle)
                }
            }
            Section { Button("Abmelden", role: .destructive) { confirmSignOut = true } }
        }
        .themedList()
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

    var body: some View {
        List {
            PageHeader(eyebrow: "Administration", title: "Updates", subtitle: "Automatische Prüfung des GitHub-Repositories.").plainRow()
            InfoNote(text: "Die App prüft automatisch, installiert Updates aber nicht unbeaufsichtigt.").plainRow()
            if let error { Label(error, systemImage: "wifi.exclamationmark").foregroundStyle(Theme.muted) }
            if let status {
                Section {
                    LabeledContent("Status", value: status.title)
                    if let message = status.error { Text(message).foregroundStyle(Theme.negative) }
                    LabeledContent("Repository", value: status.repo ?? "–")
                    LabeledContent("Zweig", value: status.branch ?? "–")
                    LabeledContent("Installiert", value: status.currentCommit.map { String($0.prefix(7)) } ?? "unbekannt")
                    LabeledContent("Neueste", value: status.latestCommit.map { String($0.prefix(7)) } ?? "–")
                    if let message = status.latestMessage { Text(message).font(.footnote).foregroundStyle(Theme.muted) }
                }
            }
        }
        .themedList()
        .navigationTitle("Updates")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await load() }
        .task { await load() }
    }

    private func load() async {
        guard let client = app.apiClient else { return }
        do { status = try await client.get("updates", as: UpdateStatus.self); error = nil }
        catch { self.error = error.localizedDescription }
    }
}
