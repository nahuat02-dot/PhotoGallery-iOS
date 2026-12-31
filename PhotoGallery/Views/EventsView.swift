import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct EventsView: View {
    @EnvironmentObject var viewModel: AppViewModel

    @State private var showNewEventAlert = false
    @State private var newEventName = ""

    @State private var frameTargetEventId: UUID?
    @State private var showFileImporter = false
    @State private var selectedFramePhotoItem: PhotosPickerItem?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(viewModel.events) { event in
                        eventRow(event)
                    }
                    .onDelete { offsets in
                        for index in offsets {
                            viewModel.deleteEvent(viewModel.events[index])
                        }
                    }
                } header: {
                    Text("Tus Eventos")
                } footer: {
                    Text("Sube un marco PNG con fondo transparente (ideal 1800×1200 px o relación 3:2 para tu Nikon y papel 4×6 de la Canon Selphy).")
                }
            }
            .navigationTitle("Eventos y Marcos")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        newEventName = ""
                        showNewEventAlert = true
                    } label: {
                        Label("Nuevo Evento", systemImage: "plus")
                    }
                }
            }
            .alert("Nuevo Evento", isPresented: $showNewEventAlert) {
                TextField("Ej. Boda Ana y Luis", text: $newEventName)
                Button("Crear") {
                    viewModel.createEvent(name: newEventName)
                }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Se creará automáticamente en Google Drive con carpetas 'Originales' y 'Con Marco'.")
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.png],
                allowsMultipleSelection: false
            ) { result in
                guard let targetId = frameTargetEventId else { return }
                switch result {
                case .success(let urls):
                    guard let url = urls.first else { return }
                    let accessing = url.startAccessingSecurityScopedResource()
                    defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                    if let data = try? Data(contentsOf: url) {
                        viewModel.setFrame(pngData: data, for: targetId)
                    }
                case .failure(let error):
                    viewModel.errorBanner = error.localizedDescription
                }
            }
            .onChange(of: selectedFramePhotoItem) { _, item in
                guard let item, let targetId = frameTargetEventId else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        viewModel.setFrame(pngData: data, for: targetId)
                    }
                    selectedFramePhotoItem = nil
                }
            }
        }
    }

    private func eventRow(_ event: PhotoEvent) -> some View {
        let isActive = viewModel.activeEvent?.id == event.id

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button {
                    viewModel.selectEvent(event)
                } label: {
                    HStack {
                        Image(systemName: isActive ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(isActive ? .blue : .secondary)
                            .font(.title3)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(event.name)
                                .font(.headline)
                                .foregroundStyle(.primary)
                            Text("\(event.photos.count) fotos • \(event.hasFrame ? "Con marco PNG" : "Sin marco")")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .buttonStyle(.plain)

                Spacer()

                if isActive {
                    Text("ACTIVO")
                        .font(.caption2.bold())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.blue.opacity(0.15), in: Capsule())
                        .foregroundStyle(.blue)
                }
            }

            // Frame thumbnail preview if set
            if let frameImg = viewModel.frameImage(for: event) {
                ZStack {
                    LinearGradient(
                        colors: [.gray.opacity(0.35), .gray.opacity(0.15)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    Image(uiImage: frameImg)
                        .resizable()
                        .scaledToFit()
                }
                .frame(height: 110)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(.secondary.opacity(0.25), lineWidth: 1)
                )
            }

            // Frame upload & Event QR buttons
            HStack(spacing: 8) {
                Button {
                    frameTargetEventId = event.id
                    showFileImporter = true
                } label: {
                    Label(event.hasFrame ? "Cambiar PNG" : "Subir PNG (Archivos)", systemImage: "folder")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.bordered)

                PhotosPicker(selection: $selectedFramePhotoItem, matching: .images) {
                    Label("Desde Fotos", systemImage: "photo")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .simultaneousGesture(TapGesture().onEnded {
                    frameTargetEventId = event.id
                })

                if event.hasFrame {
                    Button(role: .destructive) {
                        viewModel.removeFrame(for: event.id)
                    } label: {
                        Image(systemName: "trash")
                            .font(.caption)
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
        .padding(.vertical, 6)
    }
}
