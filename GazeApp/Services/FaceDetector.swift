import Vision
import CoreGraphics

class FaceDetector {

    // Returns the cropped face CGImage, or nil if no face found.
    func cropFace(from cgImage: CGImage) -> CGImage? {
        var faceBox: CGRect?

        let request = VNDetectFaceLandmarksRequest { req, _ in
            guard let results = req.results as? [VNFaceObservation],
                  let largest = results.max(by: { $0.boundingBox.area < $1.boundingBox.area })
            else { return }

            // Vision uses bottom-left origin — convert to top-left
            let v = largest.boundingBox
            faceBox = CGRect(x: v.minX, y: 1 - v.maxY, width: v.width, height: v.height)
        }

        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try? handler.perform([request])

        guard let box = faceBox else { return nil }
        let w = CGFloat(cgImage.width), h = CGFloat(cgImage.height)
        // Expand bounding box by 25% on each side so the model sees forehead/chin context
        let padX = box.width  * 0.25
        let padY = box.height * 0.25
        let padded = CGRect(
            x: max(0, box.minX - padX) * w,
            y: max(0, box.minY - padY) * h,
            width:  min(1, box.width  + padX * 2) * w,
            height: min(1, box.height + padY * 2) * h
        )
        return cgImage.cropping(to: padded)
    }

    // Returns number of faces detected (for Preview validation).
    func faceCount(in cgImage: CGImage) -> Int {
        var count = 0
        let request = VNDetectFaceLandmarksRequest { req, _ in
            count = (req.results as? [VNFaceObservation])?.count ?? 0
        }
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try? handler.perform([request])
        return count
    }

    /// Returns face detection info for preview: count, normalized bounding box (top-left origin), and area ratio.
    struct FaceInfo {
        let count: Int
        let boundingBox: CGRect?   // Normalized, top-left origin
        let areaRatio: CGFloat     // Face area / frame area
    }

    func detectFace(in cgImage: CGImage) -> FaceInfo {
        var observations: [VNFaceObservation] = []
        let request = VNDetectFaceLandmarksRequest { req, _ in
            observations = (req.results as? [VNFaceObservation]) ?? []
        }
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try? handler.perform([request])

        guard let largest = observations.max(by: { $0.boundingBox.area < $1.boundingBox.area }) else {
            return FaceInfo(count: observations.count, boundingBox: nil, areaRatio: 0)
        }

        // Vision uses bottom-left origin; convert to top-left
        let v = largest.boundingBox
        let box = CGRect(x: v.minX, y: 1 - v.maxY, width: v.width, height: v.height)
        return FaceInfo(count: observations.count, boundingBox: box, areaRatio: v.width * v.height)
    }
}

private extension CGRect {
    var area: CGFloat { width * height }
}
