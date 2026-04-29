import Vision
import CoreGraphics
import CoreImage

/// Warps a full camera frame to a canonical 448×448 face image by aligning
/// the two eye centres to fixed target positions via a 2D similarity transform
/// (rotation + uniform scale + translation).
///
/// This removes in-plane head roll and scale variation so the gaze model
/// receives a more consistent input regardless of head orientation.
/// It does NOT correct out-of-plane pitch/yaw, but those rotations change
/// the inter-ocular geometry in a way that the alignment partially compensates for.
class FaceNormalizer {

    // Target eye positions in the 448×448 output (top-left-origin convention).
    // Standard values used in face-alignment literature.
    private let targetLeftEyeNorm  = CGPoint(x: 0.35, y: 0.38)
    private let targetRightEyeNorm = CGPoint(x: 0.65, y: 0.38)

    private let outputSize = GazeConfig.inputSize   // 448
    private let ciContext  = CIContext()

    // MARK: - Public

    /// Returns a normalized 448×448 CGImage, or nil if face/landmark detection fails.
    func normalize(_ cgImage: CGImage) -> CGImage? {
        let imgW = CGFloat(cgImage.width)
        let imgH = CGFloat(cgImage.height)
        var result: CGImage?

        // VNDetectFaceLandmarksRequest detects faces AND landmarks in one pass.
        let request = VNDetectFaceLandmarksRequest { [self] req, _ in
            guard let obs = (req.results as? [VNFaceObservation])?
                      .max(by: { $0.boundingBox.area < $1.boundingBox.area }),
                  let lm = obs.landmarks else { return }
            result = self.warp(cgImage, imgW: imgW, imgH: imgH,
                               faceBox: obs.boundingBox, landmarks: lm)
        }

        try? VNImageRequestHandler(cgImage: cgImage, options: [:]).perform([request])
        return result
    }

    // MARK: - Private

    private func warp(_ cgImage: CGImage,
                       imgW: CGFloat, imgH: CGFloat,
                       faceBox: CGRect,
                       landmarks: VNFaceLandmarks2D) -> CGImage? {

        // Eye centroids in CIImage pixel space (bottom-left origin, y upward).
        // Vision and CIImage share the same bottom-left coordinate convention.
        guard let srcL = eyeCenter(landmarks.leftEye,  faceBox: faceBox, imgW: imgW, imgH: imgH),
              let srcR = eyeCenter(landmarks.rightEye, faceBox: faceBox, imgW: imgW, imgH: imgH)
        else { return nil }

        let outF = CGFloat(outputSize)

        // Convert target positions from top-left to CIImage bottom-left convention.
        let dstL = CGPoint(x: targetLeftEyeNorm.x  * outF,
                           y: (1.0 - targetLeftEyeNorm.y)  * outF)
        let dstR = CGPoint(x: targetRightEyeNorm.x * outF,
                           y: (1.0 - targetRightEyeNorm.y) * outF)

        guard let T = similarityTransform(srcA: srcL, srcB: srcR,
                                           dstA: dstL, dstB: dstR) else { return nil }

        // CIImage.transformed(by:) applies the FORWARD transform:
        // source pixel at (x,y) appears at T(x,y) in the output.
        let warped = CIImage(cgImage: cgImage).transformed(by: T)

        // Extract the 448×448 region rooted at CIImage origin (bottom-left).
        // ciContext.createCGImage flips y so the resulting CGImage has top-left origin.
        return ciContext.createCGImage(warped,
                                       from: CGRect(x: 0, y: 0, width: outF, height: outF))
    }

    /// Centroid of a Vision landmark region in CIImage pixel coordinates.
    private func eyeCenter(_ region: VNFaceLandmarkRegion2D?,
                             faceBox: CGRect,
                             imgW: CGFloat,
                             imgH: CGFloat) -> CGPoint? {
        guard let region, region.pointCount > 0 else { return nil }
        let pts = region.normalizedPoints
        // Landmark points are normalised relative to the face bounding box (bottom-left).
        let cx = pts.map(\.x).reduce(0, +) / CGFloat(pts.count)
        let cy = pts.map(\.y).reduce(0, +) / CGFloat(pts.count)
        return CGPoint(x: (faceBox.minX + cx * faceBox.width)  * imgW,
                       y: (faceBox.minY + cy * faceBox.height) * imgH)
    }

    /// Unique 2D similarity transform (rotation + uniform scale + translation)
    /// that maps (srcA, srcB) → (dstA, dstB).
    ///
    /// Matrix form: [a, -b; b, a] + [tx, ty]
    /// CGAffineTransform convention: x' = a·x + c·y + tx,  y' = b·x + d·y + ty
    private func similarityTransform(srcA: CGPoint, srcB: CGPoint,
                                      dstA: CGPoint, dstB: CGPoint) -> CGAffineTransform? {
        let sx = srcB.x - srcA.x,  sy = srcB.y - srcA.y
        let dx = dstB.x - dstA.x,  dy = dstB.y - dstA.y
        let d2 = sx*sx + sy*sy
        guard d2 > 1e-6 else { return nil }

        let a  = (dx*sx + dy*sy) / d2
        let b  = (dy*sx - dx*sy) / d2
        let tx = dstA.x - a*srcA.x + b*srcA.y
        let ty = dstA.y - b*srcA.x - a*srcA.y

        return CGAffineTransform(a: a, b: b, c: -b, d: a, tx: tx, ty: ty)
    }
}

private extension CGRect {
    var area: CGFloat { width * height }
}
