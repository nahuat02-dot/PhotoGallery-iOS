import PhotosUI
import SwiftUI

struct LiveSessionView: View {
    @EnvironmentObject var viewModel: AppViewModel
    @State private var selectedTestPhotoItem: PhotosPickerItem?
    @State private var showCameraFilesSheet = false

    var body: some View {
        LiveSessionContent(
            camera: viewModel.cameraService,
            selectedTestPhotoItem: $selectedTestPhotoItem,
            showCameraFilesSheet: $showCameraFilesSheet
        )
    }
}

private struct LiveSessionContent: View {
    @EnvironmentObject var viewModel: AppViewModel
    @ObservedObject var camera: CameraTetherService
    @Binding var selectedTestPhotoItem: PhotosPickerItem?
    @Binding var showCameraFilesSheet: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    cameraStatusCard
                    activeEventHeader
                    statusMessages

                    if let photo = viewModel.latestPhoto, let event = viewModel.activeEvent {
                        latestPhotoCard(photo: photo, event: event)
                    } else {
                        emptyCaptureCard
                    }

                    quickActionsSection
                }
                .padding()
            }
            .navigationTitle("Sesión en Vivo")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await viewModel.prepareEventFolderQR() }
                    } label: {
                        if viewModel.isEnsuringEventFolder {
                            ProgressView()
                        } else {
                            Label("QR Evento", systemImage: "qrcode")
                        }
                    }
                }
            }
            .onChange(of: selectedTestPhotoItem) { _, newItem in
                guard let newItem else { return }
                Task {
                    if let data = try? await newItem.loadTransferable(type: Data.self) {
                        let name = "TEST_\(Int(Date().timeIntervalSince1970)).jpg"
                        await viewModel.handleIncomingPhotoData(data, fileName: name)
                    }
                    selectedTestPhotoItem = nil
                }
            }
            .sheet(isPresented: $showCameraFilesSheet) {
                CameraSDFilesSheet(camera: camera)
            }
        }
    }

    // MARK: - Camera Connection Card

    private var cameraStatusCard: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(camera.connectedCameraName != nil ? Color.green.opacity(0.18) : Color.orange.opacity(0.16))
                    .frame(width: 44, height: 44)
                Image(systemName: camera.connectedCameraName != nil ? "camera.fill" : "cable.connector")
                    .font(.title3)
                    .foregroundStyle(camera.connectedCameraName != nil ? .green : .orange)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(camera.connectedCameraName ?? "Esperando cámara USB")
                    .font(.headline)
                Text(cameraSubtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if camera.isDownloadingPhoto {
                ProgressView()
            } else if camera.connectedCameraName != nil {
                Menu {
                    if camera.canTakePictureRemotely {
                        Button {
                            camera.triggerRemoteShutter()
                        } label: {
                            Label("Disparar cámara", systemImage: "camera.shutter.button")
                        }
                    }
                    Button {
                        camera.downloadLatestCameraPhoto()
                    } label: {
                        Label("Traer última foto de SD", systemImage: "arrow.down.circle")
                    }
                    Button {
                        showCameraFilesSheet = true
                    } label: {
                        Label("Ver fotos en tarjeta SD", systemImage: "sdcard")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle.fill")
                        .font(.title2)
                }
            }
        }
        .padding()
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    private var cameraSubtitle: String {
        if camera.connectedCameraName == nil {
            return "Conecta tu Nikon D7100, Canon o Sony por cable USB-C"
        }
        if !camera.isSessionOpen {
            return "Abriendo sesión PTP/USB..."
        }
        if !camera.isCatalogReady {
            return "Leyendo tarjeta SD (\(camera.cameraFilesCount) archivos)..."
        }
        return "Conectada y lista • Toma una foto con la cámara"
    }

    // MARK: - Active Event Header

    private var activeEventHeader: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("EVENTO ACTIVO")
                    .font(.caption2.bold())
                    .foregroundStyle(.secondary)
                Text(viewModel.activeEvent?.name ?? "Sin evento")
                    .font(.title3.bold())
            }
            Spacer()
            if let event = viewModel.activeEvent {
                Label(
                    event.hasFrame ? "Marco activo" : "Sin marco",
                    systemImage: event.hasFrame ? "checkmark.seal.fill" : "exclamationmark.triangle"
                )
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    (event.hasFrame ? Color.blue : Color.orange).opacity(0.15),
                    in: Capsule()
                )
                .foregroundStyle(event.hasFrame ? .blue : .orange)
            }
        }
        .padding(.horizontal, 4)
    }

    @ViewBuilder
    private var statusMessages: some View {
        if let err = viewModel.errorBanner {
            HStack {
                Image(systemName: "exclamationmark.triangle.fill")
                Text(err)
                    .font(.caption)
                Spacer()
                Button { viewModel.errorBanner = nil } label: {
                    Image(systemName: "xmark")
                }
            }
            .foregroundStyle(.white)
            .padding(12)
            .background(Color.red.gradient, in: RoundedRectangle(cornerRadius: 12))
        } else if let status = viewModel.statusBanner {
            HStack {
                Image(systemName: "info.circle.fill")
                    .foregroundStyle(.blue)
                Text(status)
                    .font(.caption)
                Spacer()
            }
            .padding(10)
            .background(Color.blue.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
        }
    }

    // MARK: - Latest Photo + Instant QR + AirPrint Card

    private func latestPhotoCard(photo: CapturedPhoto, event: PhotoEvent) -> some View {
        VStack(spacing: 16) {
            if let image = viewModel.framedUIImage(for: photo) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .shadow(color: .black.opacity(0.18), radius: 8, y: 4)
            }

            // QR Section
            VStack(spacing: 10) {
                switch photo.uploadState {
                case .processing, .uploading, .pending:
                    HStack(spacing: 10) {
                        ProgressView()
                        Text(photo.uploadState == .processing ? "Aplicando marco..." : "Subiendo a Google Drive...")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 20)

                case .completed:
                    if let qrURL = viewModel.qrURL(for: photo, in: event),
                       let qrImage = QRCodeService.generateQRCode(from: qrURL, size: 480) {
                        Text("Escanea para descargar tu foto")
                            .font(.headline)

                        Image(uiImage: qrImage)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 210, height: 210)
                            .padding(12)
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 16))
                            .shadow(color: .black.opacity(0.1), radius: 6, y: 2)
                            .onTapGesture {
                                viewModel.presentedPhotoForQR = photo
                            }

                        Button {
                            viewModel.presentedPhotoForQR = photo
                        } label: {
                            Label("Mostrar QR en pantalla completa", systemImage: "arrow.up.left.and.arrow.down.right")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }

                case .failed:
                    VStack(spacing: 8) {
                        Text(photo.errorMessage ?? "Error al subir a Google Drive")
                            .font(.caption)
                            .foregroundStyle(.red)
                            .multilineTextAlignment(.center)
                        Button {
                            Task { await viewModel.retryUpload(photo: photo, in: event.id) }
                        } label: {
                            Label("Reintentar subida a Drive", systemImage: "arrow.clockwise")
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding(.vertical, 8)
                }

                // AirPrint button right below QR
                Button {
                    viewModel.printPhoto(photo)
                } label: {
                    Label(
                        viewModel.settings.savedPrinterName.map { "Imprimir en \($0)" } ?? "Imprimir por AirPrint (Selphy)",
                        systemImage: "printer.fill"
                    )
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(.accentColor)
            }
        }
        .padding()
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20))
    }

    private var emptyCaptureCard: some View {
        VStack(spacing: 14) {
            Image(systemName: "camera.viewfinder")
                .font(.system(size: 52))
                .foregroundStyle(.secondary)
            Text("Listo para recibir fotos")
                .font(.headline)
            Text("Toma una foto con tu cámara conectada por USB-C, o prueba el flujo completo con una foto de tu carrete.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(32)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20))
    }

    // MARK: - Bottom Quick Actions

    private var quickActionsSection: some View {
        VStack(spacing: 10) {
            Button {
                Task { await viewModel.prepareEventFolderQR() }
            } label: {
                Label("Mostrar QR de la carpeta completa del evento", systemImage: "folder.badge.person.crop")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.bordered)

            HStack(spacing: 10) {
                PhotosPicker(selection: $selectedTestPhotoItem, matching: .images) {
                    Label("Probar con foto", systemImage: "photo.badge.plus")
                        .font(.subheadline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.bordered)

                if camera.connectedCameraName != nil {
                    Button {
                        if camera.canTakePictureRemotely {
                            camera.triggerRemoteShutter()
                        } else {
                            camera.downloadLatestCameraPhoto()
                        }
                    } label: {
                        Label(
                            camera.canTakePictureRemotely ? "Disparar" : "Traer última",
                            systemImage: camera.canTakePictureRemotely ? "camera.shutter.button.fill" : "arrow.down.circle.fill"
                        )
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
    }
}

// MARK: - Manual SD Card Import Sheet

private struct CameraSDFilesSheet: View {
    @ObservedObject var camera: CameraTetherService
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if camera.recentCameraFiles.isEmpty {
                    ContentUnavailableView(
                        "Sin archivos detectados",
                        systemImage: "sdcard",
                        description: Text("Asegúrate de que la cámara tenga fotos en la tarjeta SD.")
                    )
                } else {
                    ForEach(camera.recentCameraFiles, id: \.self) { file in
                        Button {
                            camera.downloadFile(file)
                            dismiss()
                        } label: {
                            HStack {
                                Image(systemName: "photo")
                                    .foregroundStyle(.blue)
                                VStack(alignment: .leading) {
                                    Text(file.name ?? "Foto")
                                        .font(.headline)
                                    Text(ByteCountFormatter.string(fromByteCount: file.fileSize, countStyle: .file))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "arrow.down.circle")
                            }
                        }
                    }
                }
            }
            .navigationTitle("Fotos en cámara")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cerrar") { dismiss() }
                }
            }
        }
    }
}
