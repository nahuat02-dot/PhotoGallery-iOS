import Combine
import Foundation
import Photos
import SwiftUI
import UIKit

@MainActor
final class AppViewModel: ObservableObject {
    @Published var events: [PhotoEvent] = []
    @Published var activeEventId: UUID?
    @Published var settings: AppSettings = AppSettings()

    @Published var isSignedInGoogle: Bool = false
    @Published var googleEmail: String?
    @Published var isAuthenticatingGoogle: Bool = false

    @Published var latestPhoto: CapturedPhoto?
    @Published var statusBanner: String?
    @Published var errorBanner: String?
    @Published var isEnsuringEventFolder: Bool = false

    /// Controls presentation of full-screen guest QR modal
    @Published var presentedPhotoForQR: CapturedPhoto?
    @Published var showEventFolderQR: Bool = false

    let cameraService = CameraTetherService()
    private let store = EventStore.shared
    private let authService = GoogleAuthService.shared
    private let driveService = GoogleDriveService.shared

    var activeEvent: PhotoEvent? {
        get {
            guard let id = activeEventId else { return events.first }
            return events.first(where: { $0.id == id }) ?? events.first
        }
        set {
            guard let updated = newValue,
                  let idx = events.firstIndex(where: { $0.id == updated.id }) else { return }
            events[idx] = updated
            store.saveEvents(events)
        }
    }

    init() {
        settings = store.loadSettings()
        events = store.loadEvents()

        if events.isEmpty {
            let defaultEvent = PhotoEvent(name: "Mi Primer Evento")
            events = [defaultEvent]
            store.saveEvents(events)
        }
        activeEventId = events.first?.id
        latestPhoto = activeEvent?.photos.first

        refreshAuthState()
        configureCameraService()
    }

    // MARK: - Camera Setup

    private func configureCameraService() {
        cameraService.ignoreRawFiles = settings.ignoreRawFiles
        cameraService.autoDownloadNewPhotos = settings.autoProcessCameraPhotos
        cameraService.onPhotoReceived = { [weak self] data, fileName in
            Task { @MainActor in
                await self?.handleIncomingPhotoData(data, fileName: fileName)
            }
        }
        cameraService.startMonitoring()
    }

    // MARK: - Settings & Google Auth

    func saveSettings() {
        store.saveSettings(settings)
        cameraService.ignoreRawFiles = settings.ignoreRawFiles
        cameraService.autoDownloadNewPhotos = settings.autoProcessCameraPhotos
    }

    func refreshAuthState() {
        isSignedInGoogle = authService.isSignedIn
        googleEmail = authService.signedInEmail
    }

    func signInWithGoogle() async {
        errorBanner = nil
        isAuthenticatingGoogle = true
        defer { isAuthenticatingGoogle = false }
        saveSettings()

        do {
            let tokens = try await authService.signIn(clientID: settings.googleClientID)
            isSignedInGoogle = true
            googleEmail = tokens.userEmail
            statusBanner = "Conectado a Google Drive\(tokens.userEmail.map { " (\($0))" } ?? "")"
        } catch {
            errorBanner = error.localizedDescription
        }
    }

    func signOutGoogle() {
        authService.signOut()
        refreshAuthState()
        statusBanner = "Sesión de Google Drive cerrada."
    }

    // MARK: - Events & Frames

    func createEvent(name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let newEvent = PhotoEvent(name: trimmed)
        events.insert(newEvent, at: 0)
        activeEventId = newEvent.id
        latestPhoto = nil
        store.saveEvents(events)
    }

    func selectEvent(_ event: PhotoEvent) {
        activeEventId = event.id
        latestPhoto = event.photos.first
    }

    func deleteEvent(_ event: PhotoEvent) {
        store.deleteFrame(fileName: event.frameFileName)
        events.removeAll { $0.id == event.id }
        if activeEventId == event.id {
            activeEventId = events.first?.id
            latestPhoto = activeEvent?.photos.first
        }
        store.saveEvents(events)
    }

    func setFrame(pngData: Data, for eventId: UUID) {
        guard let idx = events.firstIndex(where: { $0.id == eventId }) else { return }
        do {
            let fileName = try store.saveFramePNGData(pngData, for: eventId)
            events[idx].frameFileName = fileName
            store.saveEvents(events)
            statusBanner = "Marco guardado para \(events[idx].name)."
        } catch {
            errorBanner = "No se pudo guardar el marco: \(error.localizedDescription)"
        }
    }

    func removeFrame(for eventId: UUID) {
        guard let idx = events.firstIndex(where: { $0.id == eventId }) else { return }
        store.deleteFrame(fileName: events[idx].frameFileName)
        events[idx].frameFileName = nil
        store.saveEvents(events)
    }

    func frameImage(for event: PhotoEvent) -> UIImage? {
        store.loadFrameImage(fileName: event.frameFileName)
    }

    func framedUIImage(for photo: CapturedPhoto) -> UIImage? {
        store.loadCaptureImage(relativePath: photo.localFramedPath ?? photo.localOriginalPath)
    }

    // MARK: - Core Photo Pipeline (Camera -> Frame -> Dual Google Drive Upload -> QR)

    func handleIncomingPhotoData(_ rawData: Data, fileName: String) async {
        errorBanner = nil

        guard var event = activeEvent else {
            errorBanner = "Crea o selecciona un evento primero."
            return
        }
        guard let originalImage = UIImage(data: rawData) else {
            errorBanner = "No se pudo leer la imagen \(fileName)."
            return
        }

        let photoId = UUID()
        let baseName = Self.sanitizedBaseName(from: fileName)
        let originalLocalName = "\(photoId.uuidString)_orig.jpg"
        let framedLocalName = "\(photoId.uuidString)_framed.jpg"

        var captured = CapturedPhoto(
            id: photoId,
            originalFileName: "\(baseName).jpg",
            uploadState: .processing
        )

        statusBanner = "Aplicando marco a \(baseName)..."

        // 1. Save original & compose framed version off the main thread
        let frameImage = store.loadFrameImage(fileName: event.frameFileName)
        let fitMode = settings.frameFitMode
        let quality = settings.jpegQuality

        let composedResult: (origData: Data, framedData: Data)? = await Task.detached(priority: .userInitiated) {
            let origJPEG = originalImage.jpegData(compressionQuality: 0.94) ?? rawData
            let composed = FrameComposerService.compose(
                photo: originalImage,
                frame: frameImage,
                fitMode: fitMode
            )
            guard let framedJPEG = composed.jpegData(compressionQuality: quality) else {
                return nil
            }
            return (origJPEG, framedJPEG)
        }.value

        guard let composedResult else {
            errorBanner = "Error al generar la foto con marco."
            return
        }

        do {
            captured.localOriginalPath = try store.saveCaptureData(composedResult.origData, fileName: originalLocalName)
            captured.localFramedPath = try store.saveCaptureData(composedResult.framedData, fileName: framedLocalName)
        } catch {
            errorBanner = "Error guardando foto local: \(error.localizedDescription)"
            return
        }

        if settings.saveToPhotosLibrary, let imgToSave = UIImage(data: composedResult.framedData) {
            UIImageWriteToSavedPhotosAlbum(imgToSave, nil, nil, nil)
        }

        // Insert into event immediately so user sees preview & can print right away
        captured.uploadState = .uploading
        event.photos.insert(captured, at: 0)
        activeEvent = event
        latestPhoto = captured

        // 2. Upload to Google Drive (Originales + Con Marco)
        await uploadPhotoToDrive(
            photoId: photoId,
            eventId: event.id,
            originalData: composedResult.origData,
            framedData: composedResult.framedData
        )
    }

    func retryUpload(photo: CapturedPhoto, in eventId: UUID) async {
        guard let origURL = store.captureFileURL(relativePath: photo.localOriginalPath),
              let framedURL = store.captureFileURL(relativePath: photo.localFramedPath),
              let origData = try? Data(contentsOf: origURL),
              let framedData = try? Data(contentsOf: framedURL) else {
            errorBanner = "No se encontraron los archivos locales para reintentar."
            return
        }
        updatePhoto(photo.id, in: eventId) { p in
            p.uploadState = .uploading
            p.errorMessage = nil
        }
        await uploadPhotoToDrive(
            photoId: photo.id,
            eventId: eventId,
            originalData: origData,
            framedData: framedData
        )
    }

    private func uploadPhotoToDrive(
        photoId: UUID,
        eventId: UUID,
        originalData: Data,
        framedData: Data
    ) async {
        guard isSignedInGoogle else {
            updatePhoto(photoId, in: eventId) { p in
                p.uploadState = .failed
                p.errorMessage = "Inicia sesión en Google Drive en Ajustes para generar el QR."
            }
            statusBanner = "Foto lista localmente. Conecta Google Drive en Ajustes para subir y obtener QR."
            return
        }

        do {
            statusBanner = "Subiendo original y foto con marco a Google Drive..."
            let accessToken = try await authService.validAccessToken(clientID: settings.googleClientID)
            let folders = try await ensureFoldersForEvent(eventId: eventId, accessToken: accessToken)

            let fileName = events
                .first(where: { $0.id == eventId })?
                .photos
                .first(where: { $0.id == photoId })?
                .originalFileName ?? "foto.jpg"

            async let origUpload = driveService.uploadJPEG(
                data: originalData,
                fileName: fileName,
                folderId: folders.originalsFolderId,
                makePublic: false,
                accessToken: accessToken
            )
            async let framedUpload = driveService.uploadJPEG(
                data: framedData,
                fileName: "marco_\(fileName)",
                folderId: folders.framedFolderId,
                makePublic: true,
                accessToken: accessToken
            )

            let (origRes, framedRes) = try await (origUpload, framedUpload)

            updatePhoto(photoId, in: eventId) { p in
                p.driveOriginalFileId = origRes.id
                p.driveFramedFileId = framedRes.id
                p.driveFramedViewURL = framedRes.webViewLink
                p.uploadState = .completed
                p.errorMessage = nil
            }
            statusBanner = "¡Foto subida a Drive! QR listo para escanear."
        } catch {
            updatePhoto(photoId, in: eventId) { p in
                p.uploadState = .failed
                p.errorMessage = error.localizedDescription
            }
            errorBanner = error.localizedDescription
        }
    }

    /// Creates/fetches the Google Drive folder structure for an event so the Event Folder QR is ready even before the first photo.
    func prepareEventFolderQR() async {
        guard let event = activeEvent else { return }
        if event.driveFramedFolderURL != nil {
            showEventFolderQR = true
            return
        }
        guard isSignedInGoogle else {
            errorBanner = "Inicia sesión con Google Drive en Ajustes para generar el QR de la carpeta."
            return
        }

        isEnsuringEventFolder = true
        defer { isEnsuringEventFolder = false }

        do {
            let accessToken = try await authService.validAccessToken(clientID: settings.googleClientID)
            _ = try await ensureFoldersForEvent(eventId: event.id, accessToken: accessToken)
            showEventFolderQR = true
        } catch {
            errorBanner = error.localizedDescription
        }
    }

    private func ensureFoldersForEvent(eventId: UUID, accessToken: String) async throws -> DriveEventFolders {
        guard let idx = events.firstIndex(where: { $0.id == eventId }) else {
            throw GoogleDriveError.apiError("Evento no encontrado.")
        }
        let event = events[idx]
        if let root = event.driveRootFolderId,
           let orig = event.driveOriginalsFolderId,
           let framed = event.driveFramedFolderId,
           let url = event.driveFramedFolderURL {
            return DriveEventFolders(
                eventFolderId: root,
                originalsFolderId: orig,
                framedFolderId: framed,
                framedFolderURL: url
            )
        }

        let created = try await driveService.ensureEventFolders(
            rootAppFolderName: settings.driveRootAppFolderName,
            eventName: event.name,
            accessToken: accessToken
        )

        events[idx].driveRootFolderId = created.eventFolderId
        events[idx].driveOriginalsFolderId = created.originalsFolderId
        events[idx].driveFramedFolderId = created.framedFolderId
        events[idx].driveFramedFolderURL = created.framedFolderURL
        store.saveEvents(events)
        return created
    }

    // MARK: - QR & Printing Helpers

    func qrURL(for photo: CapturedPhoto, in event: PhotoEvent) -> String? {
        guard let fileId = photo.driveFramedFileId else { return nil }
        return QRCodeService.photoShareURL(
            fileId: fileId,
            eventName: event.name,
            folderId: event.driveFramedFolderId,
            templateBaseURL: settings.qrTemplateBaseURL
        )
    }

    func printPhoto(_ photo: CapturedPhoto) {
        guard let image = framedUIImage(for: photo) else {
            errorBanner = "No se pudo cargar la imagen para imprimir."
            return
        }
        AirPrintService.shared.printPhoto(
            image,
            jobName: photo.originalFileName,
            directPrinterURL: settings.savedPrinterURL
        ) { [weak self] completed, error in
            if let error {
                self?.errorBanner = "Error al imprimir: \(error.localizedDescription)"
            } else if completed {
                self?.statusBanner = "Enviado a imprimir por AirPrint."
            }
        }
    }

    func selectAirPrintPrinter() {
        AirPrintService.shared.pickPrinter(currentlySelectedURL: settings.savedPrinterURL) { [weak self] url, name in
            guard let self, let url else { return }
            self.settings.savedPrinterURL = url.absoluteString
            self.settings.savedPrinterName = name ?? "Impresora AirPrint"
            self.saveSettings()
            self.statusBanner = "Impresora guardada: \(self.settings.savedPrinterName ?? "")"
        }
    }

    // MARK: - Helpers

    private func updatePhoto(_ photoId: UUID, in eventId: UUID, mutate: (inout CapturedPhoto) -> Void) {
        guard let eIdx = events.firstIndex(where: { $0.id == eventId }),
              let pIdx = events[eIdx].photos.firstIndex(where: { $0.id == photoId }) else { return }
        mutate(&events[eIdx].photos[pIdx])
        let updated = events[eIdx].photos[pIdx]
        store.saveEvents(events)
        if latestPhoto?.id == photoId {
            latestPhoto = updated
        }
        if presentedPhotoForQR?.id == photoId {
            presentedPhotoForQR = updated
        }
    }

    private static func sanitizedBaseName(from fileName: String) -> String {
        let base = (fileName as NSString).deletingPathExtension
        let cleaned = base.replacingOccurrences(of: " ", with: "_")
        return cleaned.isEmpty ? "IMG_\(Int(Date().timeIntervalSince1970))" : cleaned
    }
}
