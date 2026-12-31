import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit

enum QRCodeService {
    private static let context = CIContext()

    /// Builds the guest-facing URL for an individual photo.
    /// If `templateBaseURL` is set (e.g. GitHub Pages URL), generates a branded download page link.
    /// Otherwise falls back directly to the Google Drive share link.
    static func photoShareURL(
        fileId: String,
        eventName: String,
        folderId: String?,
        templateBaseURL: String
    ) -> String {
        let trimmedBase = templateBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedBase.isEmpty, var components = URLComponents(string: trimmedBase) else {
            return "https://drive.google.com/file/d/\(fileId)/view"
        }

        var items = components.queryItems ?? []
        items.append(URLQueryItem(name: "id", value: fileId))
        items.append(URLQueryItem(name: "event", value: eventName))
        if let folderId, !folderId.isEmpty {
            items.append(URLQueryItem(name: "folder", value: folderId))
        }
        components.queryItems = items
        return components.url?.absoluteString ?? "https://drive.google.com/file/d/\(fileId)/view"
    }

    /// Generates a crisp, high-resolution QR code UIImage suitable for phone scanning.
    static func generateQRCode(from string: String, size: CGFloat = 600) -> UIImage? {
        guard let data = string.data(using: .utf8) else { return nil }
        let filter = CIFilter.qrCodeGenerator()
        filter.message = data
        filter.correctionLevel = "M"

        guard let outputImage = filter.outputImage else { return nil }

        let extent = outputImage.extent
        guard extent.width > 0, extent.height > 0 else { return nil }

        let scale = size / max(extent.width, extent.height)
        let scaled = outputImage.transformed(by: CGAffineTransform(scaleX: scale, y: scale))

        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else {
            return nil
        }
        return UIImage(cgImage: cgImage)
    }
}
