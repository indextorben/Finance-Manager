import SwiftUI

/// Gemeinsamer Rahmen für Bearbeiten-Formulare: Abbrechen/Sichern, Fehlermeldung, Wartezustand.
struct FormScaffold<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    var canSave = true
    /// Wirft bei Fehlern; die Meldung erscheint im Formular.
    let save: () async throws -> Void
    @ViewBuilder let content: Content
    @State private var error: String?
    @State private var isBusy = false

    var body: some View {
        NavigationStack {
            Form {
                content
                if let error {
                    Section { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.negative) }
                }
            }
            .themedList()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if isBusy { ProgressView() }
                    else { Button("Sichern") { run() }.disabled(!canSave) }
                }
            }
            .interactiveDismissDisabled(isBusy)
        }
    }

    private func run() {
        isBusy = true
        error = nil
        Task {
            do { try await save(); dismiss() }
            catch { self.error = error.localizedDescription }
            isBusy = false
        }
    }
}

/// Auswahl aus einer Liste mit Schlüssel und Titel.
struct KeyPicker: View {
    let title: String
    let choices: [(key: String, title: String)]
    @Binding var selection: String
    var body: some View {
        Picker(title, selection: $selection) {
            ForEach(choices, id: \.key) { Text($0.title).tag($0.key) }
        }
    }
}
