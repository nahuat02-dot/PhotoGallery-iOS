import Combine
import Foundation
import ImageCaptureCore
import UIKit

/// Manages USB-connected PTP/MTP cameras (Nikon D7100, Canon EOS, Sony Alpha) via Apple's ImageCaptureCore.
final class CameraTetherService: NSObject, ObservableObject {
    @Published var isBrowsing: Bool = false
    @Published var connectedCameraName: String?
    @Published var isSessionOpen: Bool = false
    @Published var isCatalogReady: Bool = false
    @Published var canTakePictureRemotely: Bool = false
    @Published var isDownloadingPhoto: Bool = false
    @Published var cameraFilesCount: Int = 0
    @Published var recentCameraFiles: [ICCameraFile] = []
    @Published var logs: [CameraLogEntry] = []

    /// Controls whether RAW files (.NEF, .CR2, .CR3, .ARW, .DNG) are skipped automatically.
    var ignoreRawFiles: Bool = true
    /// Controls whether new camera shots are downloaded automatically as soon as they arrive.
    var autoDownloadNewPhotos: Bool = true

    /// Callback fired on MainActor when a photo finishes downloading from the camera.
    var onPhotoReceived: ((Data, String) -> Void)?

    private var deviceBrowser: ICDeviceBrowser?
    private var activeCamera: ICCameraDevice?

    private static let rawExtensions: Set<String> = [
        "nef", "nrw", "cr2", "cr3", "crw", "arw", "srf", "sr2", "dng", "raf", "orf", "rw2"
    ]
    private static let imageExtensions: Set<String> = [
        "jpg", "jpeg", "heic", "png"
    ]

    override init() {
        super.init()
    }

    func startMonitoring() {
        guard deviceBrowser == nil else {
            if deviceBrowser?.isBrowsing == false {
                deviceBrowser?.start()
                DispatchQueue.main.async { self.isBrowsing = true }
            }
            return
        }

        let browser = ICDeviceBrowser()
        browser.delegate = self
        self.deviceBrowser = browser
        browser.start()
        log("Escuchando cámaras USB (Nikon / Canon / Sony)...")
        DispatchQueue.main.async {
            self.isBrowsing = true
        }
    }

    func stopMonitoring() {
        activeCamera?.requestCloseSession()
        deviceBrowser?.stop()
        DispatchQueue.main.async {
            self.isBrowsing = false
            self.isSessionOpen = false
            self.isCatalogReady = false
            self.connectedCameraName = nil
        }
    }

    /// Triggers the camera shutter remotely over USB (useful if a DSLR locks its physical shutter while tethered).
    func triggerRemoteShutter() {
        guard let camera = activeCamera else {
            log("No hay cámara conectada para disparar.")
            return
        }
        log("Enviando disparo remoto PTP a \(camera.name ?? "cámara")...")
        camera.requestTakePicture()
    }

    /// Manually downloads a specific file already on the camera's SD card.
    func downloadFile(_ file: ICCameraFile) {
        let name = file.name ?? "IMG_\(Int(Date().timeIntervalSince1970)).JPG"
        let length = off_t(file.fileSize)
        guard length > 0 else {
            log("Archivo vacío: \(name)")
            return
        }

        log("Descargando \(name) (\(ByteCountFormatter.string(fromByteCount: file.fileSize, countStyle: .file)))...")
        DispatchQueue.main.async {
            self.isDownloadingPhoto = true
        }

        file.requestReadData(atOffset: 0, length: length) { [weak self] data, error in
            guard let self else { return }
            DispatchQueue.main.async {
                self.isDownloadingPhoto = false
                if let error {
                    self.log("Error descargando \(name): \(error.localizedDescription)")
                    return
                }
                guard let data, !data.isEmpty else {
                    self.log("Datos vacíos recibidos para \(name)")
                    return
                }
                self.log("Recibida \(name) correctamente.")
                self.onPhotoReceived?(data, name)
            }
        }
    }

    /// Downloads the most recent JPEG currently on the camera's SD card.
    func downloadLatestCameraPhoto() {
        guard let latest = recentCameraFiles.first(where: { isSupportedDownloadableFile($0) }) else {
            log("No se encontró ningún JPG reciente en la cámara.")
            return
        }
        downloadFile(latest)
    }

    private func isSupportedDownloadableFile(_ file: ICCameraFile) -> Bool {
        let ext = ((file.name ?? "") as NSString).pathExtension.lowercased()
        if ignoreRawFiles && Self.rawExtensions.contains(ext) {
            return false
        }
        if Self.imageExtensions.contains(ext) {
            return true
        }
        // Allow RAW only if user disabled ignoreRawFiles
        if !ignoreRawFiles && Self.rawExtensions.contains(ext) {
            return true
        }
        return false
    }

    private func log(_ message: String) {
        DispatchQueue.main.async {
            self.logs.insert(CameraLogEntry(message: message), at: 0)
            if self.logs.count > 60 {
                self.logs.removeLast(self.logs.count - 60)
            }
        }
    }
}

// MARK: - ICDeviceBrowserDelegate

extension CameraTetherService: ICDeviceBrowserDelegate {
    func deviceBrowser(_ browser: ICDeviceBrowser, didAdd device: ICDevice, moreComing: Bool) {
        guard let camera = device as? ICCameraDevice else { return }
        let name = camera.name ?? "Cámara USB"
        log("Cámara detectada: \(name)")

        activeCamera = camera
        camera.delegate = self

        DispatchQueue.main.async {
            self.connectedCameraName = name
            self.isCatalogReady = false
            self.recentCameraFiles = []
            self.cameraFilesCount = 0
        }

        camera.requestOpenSession()
    }

    func deviceBrowser(_ browser: ICDeviceBrowser, didRemove device: ICDevice, moreGoing: Bool) {
        guard let camera = device as? ICCameraDevice, camera == activeCamera else { return }
        log("Cámara desconectada: \(camera.name ?? "Cámara USB")")
        activeCamera = nil
        DispatchQueue.main.async {
            self.connectedCameraName = nil
            self.isSessionOpen = false
            self.isCatalogReady = false
            self.canTakePictureRemotely = false
            self.recentCameraFiles = []
            self.cameraFilesCount = 0
        }
    }
}

// MARK: - ICCameraDeviceDelegate

extension CameraTetherService: ICCameraDeviceDelegate {
    func didRemove(_ device: ICDevice) {
        log("Dispositivo removido: \(device.name ?? "")")
    }

    func device(_ device: ICDevice, didOpenSessionWithError error: (any Error)?) {
        if let error {
            log("Error al abrir sesión USB: \(error.localizedDescription)")
            return
        }
        log("Sesión USB abierta. Indexando tarjeta SD...")
        let supportsTakePicture = (device as? ICCameraDevice)?.capabilities.contains(
            .cameraDeviceCanTakePicture
        ) ?? false

        DispatchQueue.main.async {
            self.isSessionOpen = true
            self.canTakePictureRemotely = supportsTakePicture
        }
    }

    func device(_ device: ICDevice, didCloseSessionWithError error: (any Error)?) {
        log("Sesión USB cerrada.")
        DispatchQueue.main.async {
            self.isSessionOpen = false
            self.isCatalogReady = false
        }
    }

    func deviceDidBecomeReady(withCompleteContentCatalog device: ICCameraDevice) {
        log("Catálogo listo (\(recentCameraFiles.count) fotos existentes). Esperando nuevos disparos...")
        DispatchQueue.main.async {
            self.isCatalogReady = true
        }
    }

    func cameraDevice(_ camera: ICCameraDevice, didAdd items: [ICCameraItem]) {
        let newFiles = items.compactMap { $0 as? ICCameraFile }
        guard !newFiles.isEmpty else { return }

        DispatchQueue.main.async {
            // Keep most recent files at the top for quick manual import
            self.recentCameraFiles.insert(contentsOf: newFiles.reversed(), at: 0)
            if self.recentCameraFiles.count > 100 {
                self.recentCameraFiles = Array(self.recentCameraFiles.prefix(100))
            }
            self.cameraFilesCount += newFiles.count

            // Only auto-download photos taken AFTER initial SD card indexing finishes!
            guard self.isCatalogReady, self.autoDownloadNewPhotos else { return }

            for file in newFiles {
                let name = file.name ?? "archivo"
                if self.isSupportedDownloadableFile(file) {
                    self.log("Nuevo disparo detectado: \(name)")
                    self.downloadFile(file)
                } else {
                    self.log("Omitido (RAW/no JPG): \(name)")
                }
            }
        }
    }

    func cameraDevice(_ camera: ICCameraDevice, didRemove items: [ICCameraItem]) {
        let removedNames = Set(items.compactMap(\.name))
        DispatchQueue.main.async {
            self.recentCameraFiles.removeAll { removedNames.contains($0.name ?? "") }
        }
    }

    func cameraDevice(_ camera: ICCameraDevice, didReceiveThumbnail thumbnail: CGImage?, for item: ICCameraItem, error: (any Error)?) {}

    func cameraDevice(_ camera: ICCameraDevice, didReceiveMetadata metadata: [AnyHashable: Any]?, for item: ICCameraItem, error: (any Error)?) {}

    func cameraDevice(_ camera: ICCameraDevice, didRenameItems items: [ICCameraItem]) {}

    func cameraDeviceDidChangeCapability(_ camera: ICCameraDevice) {
        let supportsTakePicture = camera.capabilities.contains(.cameraDeviceCanTakePicture)
        DispatchQueue.main.async {
            self.canTakePictureRemotely = supportsTakePicture
        }
    }

    func cameraDevice(_ camera: ICCameraDevice, didReceivePTPEvent eventData: Data) {
        log("Evento PTP recibido (\(eventData.count) bytes)")
    }

    func cameraDeviceDidRemoveAccessRestriction(_ device: ICDevice) {
        log("Restricción de acceso USB removida.")
    }

    func cameraDeviceDidEnableAccessRestriction(_ device: ICDevice) {
        log("Cámara reportó restricción de acceso USB.")
    }

    func cameraDevice(_ cameraDevice: ICCameraDevice, shouldGetThumbnailOf item: ICCameraItem) -> Bool {
        false
    }

    func cameraDevice(_ cameraDevice: ICCameraDevice, shouldGetMetadataOf item: ICCameraItem) -> Bool {
        false
    }
}
