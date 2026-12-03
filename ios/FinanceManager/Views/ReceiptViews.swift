import SwiftUI
import PhotosUI
import PDFKit
import UniformTypeIdentifiers

/// Belege: Liste, Ansehen, Hochladen (Foto oder Datei).
struct ReceiptsView: View {
    @Environment(AppModel.self) private var app
    @State private var list = RemoteList<ReceiptInfo>(path: "receipts")
    @State private var photo: PhotosPickerItem?
    @State private var importing = false
    @State private var message: String?
    @State private var isUploading = false
    @State private var assignTo = ""
    @State private var deleting: ReceiptInfo?

    var body: some View {
        List {
            PageHeader(eyebrow: nil, title: "Belege & Dokumente", subtitle: "PDF, JPG und PNG, geschützt über authentifizierte Auslieferung.").plainRow()
            VStack(alignment: .leading, spacing: 10) {
                Text("Zuordnung").font(.footnote).foregroundStyle(Theme.muted)
                Picker("Zuordnung", selection: $assignTo) {
                    Text("Keine Zuordnung").tag("")
                    ForEach(app.data?.recent ?? []) { item in
                        Text("\(Day.display(item.date)) · \(item.description)").tag(item.id)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu).tint(Theme.text)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12).padding(.vertical, 10)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.controlRadius))
                .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius).stroke(Theme.border, lineWidth: 1))
                PhotosPicker(selection: $photo, matching: .images) {
                    Label("Foto auswählen", systemImage: "photo")
                        .font(.body).foregroundStyle(Theme.text)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.controlRadius))
                        .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius).stroke(Theme.border, lineWidth: 1))
                }
                Button { importing = true } label: { Text("Datei hochladen") }
                    .buttonStyle(PrimaryButtonStyle())
            }
            .cardRow()
            if let error = list.error { Label(error, systemImage: "wifi.exclamationmark").foregroundStyle(Theme.muted).plainRow() }
            if let message { Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.negative).plainRow() }
            if isUploading { HStack { ProgressView(); Text("Wird hochgeladen …").foregroundStyle(Theme.muted) }.plainRow() }
            if list.hasLoaded && list.items.isEmpty {
                ContentUnavailableView("Noch keine Belege", systemImage: "paperclip",
                                       description: Text("Lade ein Foto oder eine PDF-Datei hoch."))
                    .plainRow()
            }
            ForEach(list.items) { item in
                NavigationLink { ReceiptViewer(receipt: item) } label: {
                    HStack(spacing: 12) {
                        IconTile(systemName: item.mimeType == "application/pdf" ? "doc.richtext" : "photo", size: 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.originalName).foregroundStyle(Theme.text)
                            Text([Day.display(item.created), item.transactionDescription].compactMap { $0 }.joined(separator: " · "))
                                .font(.footnote).foregroundStyle(Theme.muted)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
                .cardRow()
                .swipeActions(allowsFullSwipe: false) {
                    Button("Löschen", role: .destructive) { deleting = item }
                }
            }
        }
        .themedCards()
        .confirmationDialog("Beleg löschen?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible) {
            Button("Löschen", role: .destructive) { if let item = deleting { delete(item) } }
        } message: { Text("Die Datei wird dauerhaft entfernt.") }
        .navigationTitle("Belege")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                PhotosPicker(selection: $photo, matching: .images) { Image(systemName: "camera") }
                    .accessibilityLabel("Foto wählen")
                Button("Datei wählen", systemImage: "folder") { importing = true }
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.pdf, .jpeg, .png]) { result in
            guard case .success(let url) = result else { return }
            Task { await uploadFile(url) }
        }
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task { await uploadPhoto(item) }
        }
        .refreshable { await list.load(using: app.apiClient) }
        .task { await list.load(using: app.apiClient) }
    }

    private func delete(_ item: ReceiptInfo) {
        Task {
            do {
                try await app.apiClient?.write("receipts/\(item.id)", method: "DELETE")
                await list.load(using: app.apiClient)
            } catch { message = error.localizedDescription }
        }
    }

    private func uploadPhoto(_ item: PhotosPickerItem) async {
        defer { photo = nil }
        guard let data = try? await item.loadTransferable(type: Data.self),
              let jpeg = UIImage(data: data)?.jpegData(compressionQuality: 0.85) else {
            message = "Das Foto konnte nicht gelesen werden."
            return
        }
        await send(jpeg, name: "Foto-\(Day.wireFormat(.now)).jpg", mime: "image/jpeg")
    }

    private func uploadFile(_ url: URL) async {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { message = "Die Datei konnte nicht gelesen werden."; return }
        let mime = url.pathExtension.lowercased() == "pdf" ? "application/pdf" : url.pathExtension.lowercased() == "png" ? "image/png" : "image/jpeg"
        await send(data, name: url.lastPathComponent, mime: mime)
    }

    private func send(_ data: Data, name: String, mime: String) async {
        guard let client = app.apiClient else { return }
        isUploading = true
        message = nil
        defer { isUploading = false }
        do {
            try await client.upload("receipts", file: data, filename: name, mimeType: mime, transactionId: assignTo.isEmpty ? nil : assignTo)
            await list.load(using: app.apiClient)
        } catch {
            message = error.localizedDescription
        }
    }
}

struct ReceiptViewer: View {
    @Environment(AppModel.self) private var app
    let receipt: ReceiptInfo
    @State private var data: Data?
    @State private var error: String?
    @State private var notice: String?

    private func assign(_ transactionId: String?) {
        Task {
            do {
                try await app.apiClient?.write("receipts/\(receipt.id)/transaction", method: "PUT",
                                               body: ReceiptAssignPayload(transactionId: transactionId))
                notice = transactionId == nil ? "Die Zuordnung wurde gelöst." : "Der Beleg ist jetzt der Buchung zugeordnet."
            } catch { notice = error.localizedDescription }
        }
    }

    var body: some View {
        Group {
            if let data {
                if receipt.mimeType == "application/pdf" { PDFKitView(data: data) }
                else if let image = UIImage(data: data) {
                    ScrollView([.horizontal, .vertical]) { Image(uiImage: image).resizable().scaledToFit().accessibilityLabel(receipt.originalName) }
                } else { ContentUnavailableView("Nicht darstellbar", systemImage: "doc") }
            } else if let error {
                ContentUnavailableView("Beleg nicht geladen", systemImage: "wifi.exclamationmark", description: Text(error))
            } else {
                ProgressView()
            }
        }
        .themedScreen()
        .navigationTitle(receipt.originalName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Menu("Buchung zuordnen", systemImage: "link") {
                ForEach(app.data?.recent ?? []) { item in
                    Button("\(Day.display(item.date)) · \(item.description)") { assign(item.id) }
                }
                Button("Zuordnung lösen", role: .destructive) { assign(nil) }
            }
        }
        .alert("Zuordnung", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
            Button("OK") { notice = nil }
        } message: { Text(notice ?? "") }
        .task {
            guard let client = app.apiClient else { return }
            do { data = try await client.download("receipts/\(receipt.id)/file") }
            catch { self.error = error.localizedDescription }
        }
    }
}

private struct PDFKitView: UIViewRepresentable {
    let data: Data
    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.document = PDFDocument(data: data)
        return view
    }
    func updateUIView(_ view: PDFView, context: Context) {}
}
