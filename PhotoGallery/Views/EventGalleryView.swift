import SwiftUI

struct EventGalleryView: View {
    @EnvironmentObject var viewModel: AppViewModel

    private let columns = [
        GridItem(.adaptive(minimum: 150), spacing: 12)
    ]

    var body: some View {
        NavigationStack {
            Group {
                if let event = viewModel.activeEvent, !event.photos.isEmpty {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(event.photos) { photo in
                                galleryTile(photo: photo, event: event)
                            }
                        }
                        .padding()
                    }
                } else {
                    ContentUnavailableView(
                        "Aún no hay fotos",
                        systemImage: "photo.stack",
                        description: Text("Las fotos tomadas en el evento activo aparecerán aquí para volver a mostrar su QR o reimprimirlas.")
                    )
                }
            }
            .navigationTitle(viewModel.activeEvent?.name ?? "Galería")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await viewModel.prepareEventFolderQR() }
                    } label: {
                        Label("QR Carpeta", systemImage: "qrcode")
                    }
                }
            }
        }
    }

    private func galleryTile(photo: CapturedPhoto, event: PhotoEvent) -> some View {
        Button {
            viewModel.presentedPhotoForQR = photo
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                ZStack(alignment: .topTrailing) {
                    if let img = viewModel.framedUIImage(for: photo) {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFill()
                            .frame(height: 125)
                            .clipped()
                    } else {
                        Rectangle()
                            .fill(Color.secondary.opacity(0.2))
                            .frame(height: 125)
                    }

                    statusBadge(for: photo.uploadState)
                        .padding(6)
                }
                .clipShape(RoundedRectangle(cornerRadius: 12))

                HStack {
                    Text(photo.capturedAt, style: .time)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Image(systemName: "qrcode")
                        .font(.caption)
                        .foregroundStyle(.blue)
                }
            }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func statusBadge(for state: CapturedPhoto.UploadState) -> some View {
        switch state {
        case .completed:
            Image(systemName: "checkmark.icloud.fill")
                .font(.caption)
                .padding(5)
                .background(.ultraThinMaterial, in: Circle())
                .foregroundStyle(.green)
        case .uploading, .processing, .pending:
            ProgressView()
                .scaleEffect(0.7)
                .padding(5)
                .background(.ultraThinMaterial, in: Circle())
        case .failed:
            Image(systemName: "exclamationmark.icloud.fill")
                .font(.caption)
                .padding(5)
                .background(.ultraThinMaterial, in: Circle())
                .foregroundStyle(.red)
        }
    }
}
