import UIKit

enum FrameComposerService {
    /// Composites a camera photo underneath a transparent PNG event frame.
    /// - Parameters:
    ///   - photo: Original captured UIImage (automatically normalized for EXIF orientation).
    ///   - frame: Optional transparent PNG overlay. If nil, returns the normalized original photo.
    ///   - fitMode: `.aspectFill` fills the frame canvas completely (ideal for 3:2 / 4x6 prints); `.aspectFit` preserves full photo with background fill.
    ///   - maxDimension: Caps output resolution (default 3000px = 500 DPI on 4x6 Selphy prints, fast upload).
    static func compose(
        photo: UIImage,
        frame: UIImage?,
        fitMode: FrameFitMode = .aspectFill,
        maxDimension: CGFloat = 3000
    ) -> UIImage {
        let normalizedPhoto = normalizeOrientation(photo)
        guard let frame else {
            return downscaleIfNeeded(normalizedPhoto, maxDimension: maxDimension)
        }

        let normalizedFrame = normalizeOrientation(frame)

        // Match canvas aspect ratio to the uploaded PNG frame (e.g., 1800x1200 for 4x6 landscape or 1200x1800 portrait)
        let canvasSize = scaledSize(for: normalizedFrame.size, maxDimension: maxDimension)

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true

        let renderer = UIGraphicsImageRenderer(size: canvasSize, format: format)
        return renderer.image { context in
            // Clean black background behind photo in case aspectFit leaves margins
            UIColor.black.setFill()
            context.fill(CGRect(origin: .zero, size: canvasSize))

            // Draw camera photo scaled to canvas
            let photoRect = targetRect(
                contentSize: normalizedPhoto.size,
                in: canvasSize,
                mode: fitMode
            )
            normalizedPhoto.draw(in: photoRect)

            // Draw transparent PNG frame on top
            normalizedFrame.draw(in: CGRect(origin: .zero, size: canvasSize))
        }
    }

    private static func targetRect(contentSize: CGSize, in canvas: CGSize, mode: FrameFitMode) -> CGRect {
        guard contentSize.width > 0, contentSize.height > 0 else {
            return CGRect(origin: .zero, size: canvas)
        }
        let widthRatio = canvas.width / contentSize.width
        let heightRatio = canvas.height / contentSize.height
        let scale: CGFloat
        switch mode {
        case .aspectFill:
            scale = max(widthRatio, heightRatio)
        case .aspectFit:
            scale = min(widthRatio, heightRatio)
        }

        let drawWidth = contentSize.width * scale
        let drawHeight = contentSize.height * scale
        let x = (canvas.width - drawWidth) / 2.0
        let y = (canvas.height - drawHeight) / 2.0
        return CGRect(x: x, y: y, width: drawWidth, height: drawHeight)
    }

    private static func scaledSize(for size: CGSize, maxDimension: CGFloat) -> CGSize {
        let longest = max(size.width, size.height)
        guard longest > maxDimension, longest > 0 else {
            return CGSize(width: round(size.width), height: round(size.height))
        }
        let ratio = maxDimension / longest
        return CGSize(width: round(size.width * ratio), height: round(size.height * ratio))
    }

    private static func downscaleIfNeeded(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let target = scaledSize(for: image.size, maxDimension: maxDimension)
        if target == image.size { return image }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: target, format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }

    /// Fixes EXIF orientation so rotated Nikon/Canon/Sony portrait photos render upright.
    private static func normalizeOrientation(_ image: UIImage) -> UIImage {
        if image.imageOrientation == .up { return image }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        let renderer = UIGraphicsImageRenderer(size: image.size, format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: image.size))
        }
    }
}
