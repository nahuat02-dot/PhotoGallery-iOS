import Foundation

struct PhotoEvent: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var createdAt: Date = Date()
    /// Relative filename inside Documents/Frames/ (PNG with transparent background)
    var frameFileName: String?
    /// Google Drive folder IDs created automatically for this event
    var driveRootFolderId: String?
    var driveOriginalsFolderId: String?
    var driveFramedFolderId: String?
    var driveFramedFolderURL: String?
    var photos: [CapturedPhoto] = []

    var hasFrame: Bool {
        frameFileName != nil
    }
}

struct CapturedPhoto: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var originalFileName: String
    var capturedAt: Date = Date()
    /// Local cached paths relative to Documents/Captures/
    var localOriginalPath: String?
    var localFramedPath: String?
    /// Google Drive metadata
    var driveOriginalFileId: String?
    var driveFramedFileId: String?
    var driveFramedViewURL: String?
    var uploadState: UploadState = .pending
    var errorMessage: String?

    enum UploadState: String, Codable, Equatable {
        case pending
        case processing
        case uploading
        case completed
        case failed
    }
}

enum FrameFitMode: String, Codable, CaseIterable, Identifiable {
    case aspectFill = "fill"
    case aspectFit = "fit"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .aspectFill: return "Llenar marco (recorte 3:2)"
        case .aspectFit: return "Ajustar sin recortar"
        }
    }
}

struct AppSettings: Codable, Equatable {
    /// Google Cloud Console -> iOS OAuth Client ID
    var googleClientID: String = "911197860504-hs7mvntq26tgg56bhd93nc51eb644kqf.apps.googleusercontent.com"
    /// Public URL of your free GitHub Pages branded download template
    var qrTemplateBaseURL: String = "https://nahuat02-dot.github.io/galeria/"
    /// Root folder name inside Google Drive where all events are organized
    var driveRootAppFolderName: String = "PhotoGallery Eventos"
    /// Ignore RAW files (.NEF, .CR2, .CR3, .ARW, .DNG) when shooting RAW+JPEG for instant transfer
    var ignoreRawFiles: Bool = true
    /// Automatically process & upload every new photo from the tethered USB camera
    var autoProcessCameraPhotos: Bool = true
    /// Save a local copy of framed photos to iPhone Photos library
    var saveToPhotosLibrary: Bool = false
    /// How the camera photo is fitted underneath the PNG frame
    var frameFitMode: FrameFitMode = .aspectFill
    /// JPEG compression quality for uploaded framed photos (0.6 - 1.0)
    var jpegQuality: Double = 0.90
    /// Saved AirPrint printer URL (e.g. Canon SELPHY CP1500)
    var savedPrinterURL: String?
    var savedPrinterName: String?

    var reversedGoogleClientID: String? {
        let trimmed = googleClientID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let parts = trimmed.components(separatedBy: ".")
        guard parts.count >= 4 else { return nil }
        return parts.reversed().joined(separator: ".")
    }
}

struct CameraLogEntry: Identifiable, Equatable {
    let id = UUID()
    let timestamp: Date = Date()
    let message: String
}
