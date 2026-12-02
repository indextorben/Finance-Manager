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

    var body: some View {
        List {
            if let error = list.error { Label(error, systemImage: "wifi.exclamationmark").foregroundStyle(Theme.muted) }
            if let message { Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.negative) }
            if isUploading { HStack { ProgressView(); Text("Wird hochgeladen …").foregroundStyle(Theme.muted) } }
            ForEach(list.items) { item in
                NavigationLink { ReceiptViewer(receipt: item) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: item.mimeType == "application/pdf" ? "doc.richtext" : "photo")
                            .foregroundStyle(Theme.accent)
                            .frame(width: 36, height: 36)
                            .background(Theme.subtle, in: RoundedRectangle(cornerRadius: Theme.controlRadius))
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.originalName).foregroundStyle(Theme.text)
                            Text([Day.display(item.created), item.transactionDescription].compactMap { $0 }.joined(separator: " · "))
                                .font(.footnote).foregroundStyle(Theme.muted)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .themedCards()
        .overlay { if list.hasLoaded && list.items.isEmpty { ContentUnavailableView("Keine Belege", systemImage: "paperclip") } }
        .navigationTitle("Belege")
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
            try await client.upload("receipts", file: data, filename: name, mimeType: mime)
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
