//
//  ReferencePhotoQuality.swift  ·  Phase 1 step 5: creator feedback for bad reference photos.
//  Advisory only — never blocks saving. CheckpointEditorView shows these as a calm inline
//  message (text + symbol, never color alone) after a reference photo is added.
//
//  The "pure" half (xWarning(for: <already-computed number>)) is what's unit-tested — the
//  image-driven half wraps Core Image/Vision and is best-effort: a failure (or an environment
//  that can't run Vision at all) just skips that one check rather than showing a bogus warning.
//

import CoreImage
import UIKit
import Vision

nonisolated enum ReferencePhotoQuality {

    struct Warning: Equatable, Sendable {
        let symbol: String
        let message: String
    }

    // MARK: - Pure checks (unit-tested without needing a real image)

    static func brightnessWarning(forAverageLuminance luminance: Double,
                                   darkThreshold: Double = 0.15,
                                   brightThreshold: Double = 0.92) -> Warning? {
        if luminance < darkThreshold {
            return Warning(symbol: "moon.fill", message: "This photo looks dark. Try better lighting.")
        }
        if luminance > brightThreshold {
            return Warning(symbol: "sun.max.fill", message: "This photo looks washed out. Try softer, more even lighting.")
        }
        return nil
    }

    static func blurWarning(forEdgeStrength edgeStrength: Double, threshold: Double = 0.04) -> Warning? {
        guard edgeStrength < threshold else { return nil }
        return Warning(symbol: "camera.metering.unknown", message: "This photo looks blurry. Hold steady and try again.")
    }

    /// `fraction` is the salient object's share of the frame (0...1), or nil when Vision found
    /// no clear subject at all — that nil case itself is the "mostly background" signal.
    static func subjectSizeWarning(forSalientFraction fraction: Double?, tinyThreshold: Double = 0.05) -> Warning? {
        guard let fraction else {
            return Warning(symbol: "viewfinder", message: "Hard to tell what to focus on. Fill more of the frame with the object.")
        }
        guard fraction < tinyThreshold else { return nil }
        return Warning(symbol: "arrow.up.left.and.arrow.down.right", message: "The object looks small in the frame. Try moving closer.")
    }

    static func nearDuplicateWarning(forMinDistanceToExisting distance: Float?, threshold: Float = 0.12) -> Warning? {
        guard let distance, distance < threshold else { return nil }
        return Warning(symbol: "square.on.square", message: "This looks a lot like another reference photo you already added. Try a different angle.")
    }

    // MARK: - Image-driven measurements (Core Image; no CoreML, so these don't need Vision's
    // on-device models to be available)

    static func averageLuminance(of image: UIImage) -> Double? {
        guard let ciImage = CIImage(image: image) else { return nil }
        guard let filter = CIFilter(name: "CIAreaAverage") else { return nil }
        filter.setValue(ciImage, forKey: kCIInputImageKey)
        filter.setValue(CIVector(cgRect: ciImage.extent), forKey: kCIInputExtentKey)
        guard let output = filter.outputImage else { return nil }
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = CIContext(options: [.workingColorSpace: NSNull()])
        context.render(output, toBitmap: &pixel, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                       format: .RGBA8, colorSpace: nil)
        let r = Double(pixel[0]) / 255, g = Double(pixel[1]) / 255, b = Double(pixel[2]) / 255
        return 0.2126 * r + 0.7152 * g + 0.0722 * b
    }

    static func edgeStrength(of image: UIImage) -> Double? {
        guard let ciImage = CIImage(image: image) else { return nil }
        guard let edges = CIFilter(name: "CIEdges") else { return nil }
        edges.setValue(ciImage, forKey: kCIInputImageKey)
        edges.setValue(4.0, forKey: kCIInputIntensityKey)
        guard let edgeImage = edges.outputImage else { return nil }
        guard let average = CIFilter(name: "CIAreaAverage") else { return nil }
        average.setValue(edgeImage, forKey: kCIInputImageKey)
        average.setValue(CIVector(cgRect: ciImage.extent), forKey: kCIInputExtentKey)
        guard let output = average.outputImage else { return nil }
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = CIContext(options: [.workingColorSpace: NSNull()])
        context.render(output, toBitmap: &pixel, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                       format: .RGBA8, colorSpace: nil)
        return (Double(pixel[0]) + Double(pixel[1]) + Double(pixel[2])) / (3 * 255)
    }

    /// nil = Vision ran fine but found no clear salient subject (the "mostly background" case).
    /// Throws only if the Vision request itself couldn't run (an environment issue, or no image) —
    /// callers should skip the subject-size check entirely in that case, not show a warning.
    static func salientFraction(of image: UIImage) throws -> Double? {
        guard let cg = image.cgImage else { throw VisionMatcher.MatchError.noImage }
        let handler = VNImageRequestHandler(cgImage: cg, orientation: image.cgOrientation)
        let request = VNGenerateObjectnessBasedSaliencyImageRequest()
        try handler.perform([request])
        guard let object = request.results?.first?.salientObjects?.max(by: { $0.confidence < $1.confidence }) else {
            return nil
        }
        let box = object.boundingBox
        return Double(box.width * box.height)
    }

    /// All advisory checks for one newly-added reference photo. Never throws; each check is
    /// independently best-effort and simply contributes nothing if it can't run.
    static func warnings(for image: UIImage, existingReferencePrints: [Data]) -> [Warning] {
        var warnings: [Warning] = []

        if let luminance = averageLuminance(of: image), let w = brightnessWarning(forAverageLuminance: luminance) {
            warnings.append(w)
        }
        if let edge = edgeStrength(of: image), let w = blurWarning(forEdgeStrength: edge) {
            warnings.append(w)
        }
        do {
            let fraction = try salientFraction(of: image)
            if let w = subjectSizeWarning(forSalientFraction: fraction) { warnings.append(w) }
        } catch {
            // Vision unavailable here — skip this one check rather than show a bogus warning.
        }
        if let newPrint = try? VisionMatcher.makeReferencePrint(from: image) {
            let distance = minDistance(newPrint, to: existingReferencePrints)
            if let w = nearDuplicateWarning(forMinDistanceToExisting: distance) { warnings.append(w) }
        }

        return warnings
    }

    private static func minDistance(_ printData: Data, to existing: [Data]) -> Float? {
        guard let newPrint = try? NSKeyedUnarchiver.unarchivedObject(ofClass: VNFeaturePrintObservation.self, from: printData) else {
            return nil
        }
        var best: Float?
        for data in existing {
            guard let other = try? NSKeyedUnarchiver.unarchivedObject(ofClass: VNFeaturePrintObservation.self, from: data) else { continue }
            var d: Float = 0
            guard (try? newPrint.computeDistance(&d, to: other)) != nil else { continue }
            best = min(best ?? .greatestFiniteMagnitude, d)
        }
        return best
    }
}
