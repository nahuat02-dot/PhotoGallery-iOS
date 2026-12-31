import SwiftUI

struct IndividualPhotoQRModal: View {
    @EnvironmentObject var viewModel: AppViewModel
    @Environment(\.dismiss) private var dismiss

    let photo: CapturedPhoto
    let event: PhotoEvent

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    Text(event.name)
                        .font(.title2.bold())
                        .multilineTextAlignment(.center)

                    if let image = viewModel.framedUIImage(for: photo) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 240)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                            .shadow(radius: 6)
                    }

                    if let qrURL = viewModel.qrURL(for: photo, in: event),
                       let qrImage = QRCodeService.generateQRCode(from: qrURL, size: 600) {
                        VStack(spacing: 10) {
                            Text("Escanea el código QR para descargar tu foto")
                                .font(.headline)
                                .multilineTextAlignment(.center)

                            Image(uiImage: qrImage)
                                .interpolation(.none)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 260, height: 260)
                                .padding(16)
                                .background(Color.white, in: RoundedRectangle(cornerRadius: 20))
                                .shadow(color: .black.opacity(0.14), radius: 10, y: 4)
                        }
                    } else if photo.uploadState == .failed {
                        VStack(spacing: 10) {
                            Text(photo.errorMessage ?? "No se pudo subir esta foto a Google Drive.")
                                .font(.subheadline)
                                .foregroundStyle(.red)
                                .multilineTextAlignment(.center)
                            Button {
                                Task { await viewModel.retryUpload(photo: photo, in: event.id) }
                            } label: {
                                Label("Reintentar subida", systemImage: "arrow.clockwise")
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    } else {
                        ProgressView("Generando enlace de Google Drive...")
                            .padding()
                    }

                    // Print option directly below QR
                    Button {
                        viewModel.printPhoto(photo)
                    } label: {
                        Label(
                            viewModel.settings.savedPrinterName.map { "Imprimir en \($0)" } ?? "Imprimir por AirPrint (Canon Selphy)",
                            systemImage: "printer.fill"
                        )
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.accentColor)
                }
                .padding(24)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Listo") { dismiss() }
                }
            }
        }
    }
}

struct EventFolderQRModal: View {
    @Environment(\.dismiss) private var dismiss
    let event: PhotoEvent

    var body: some View {
        NavigationStack {
            VStack(spacing: 22) {
                Spacer()

                Image(systemName: "photo.on.rectangle.angled")
                    .font(.system(size: 44))
                    .foregroundStyle(.blue)

                VStack(spacing: 6) {
                    Text(event.name)
                        .font(.title.bold())
                        .multilineTextAlignment(.center)
                    Text("Escanea para ver y descargar todas las fotos del evento")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }

                if let url = event.driveFramedFolderURL,
                   let qrImage = QRCodeService.generateQRCode(from: url, size: 640) {
                    Image(uiImage: qrImage)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 280, height: 280)
                        .padding(18)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 22))
                        .shadow(color: .black.opacity(0.15), radius: 12, y: 4)

                    ShareLink(item: URL(string: url)!) {
                        Label("Compartir enlace de la carpeta", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(.bordered)
                } else {
                    Text("Aún no se ha creado la carpeta en Google Drive para este evento.")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }

                Spacer()
            }
            .padding(24)
            .navigationTitle("Galería Completa")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Listo") { dismiss() }
                }
            }
        }
    }
}
