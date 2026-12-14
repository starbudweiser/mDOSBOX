import CoreGraphics
import Foundation
import ImageIO
import Vision

/// Service OCR hors ligne optimisé pour les écrans MS-DOS (polices VGA 8×8 upscalées ×3 en nearest-neighbor).
public enum ScreenOCRService {
    public static func recognizeText(at imageURL: URL) async throws -> String {
        guard let src = CGImageSourceCreateWithURL(imageURL as CFURL, nil),
              let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
            return ""
        }

        let prepared = upscaleNearestIfLowRes(cg) ?? cg
        return try await withCheckedThrowingContinuation { cont in
            let req = VNRecognizeTextRequest { request, error in
                if let error {
                    cont.resume(throwing: error)
                    return
                }
                let obs = request.results as? [VNRecognizedTextObservation] ?? []
                let lines = obs.compactMap { $0.topCandidates(1).first?.string }
                cont.resume(returning: lines.joined(separator: "\n"))
            }
            req.recognitionLevel = .accurate
            req.usesLanguageCorrection = true
            req.recognitionLanguages = ["en-US", "fr-FR", "es-ES", "it-IT"]

            let handler = VNImageRequestHandler(cgImage: prepared, options: [:])
            do {
                try handler.perform([req])
            } catch {
                cont.resume(throwing: error)
            }
        }
    }

    private static func upscaleNearestIfLowRes(_ image: CGImage) -> CGImage? {
        let w = image.width
        let h = image.height
        guard w > 0, h > 0, w <= 800 else { return image }
        let scale = w <= 400 ? 3 : 2
        let nw = w * scale
        let nh = h * scale
        guard let cs = image.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(
                data: nil,
                width: nw,
                height: nh,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: cs,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            return image
        }
        ctx.interpolationQuality = .none
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: nw, height: nh))
        return ctx.makeImage()
    }
}
