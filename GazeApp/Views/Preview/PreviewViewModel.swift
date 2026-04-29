import Foundation
import Combine
import CoreImage
import CoreVideo

class PreviewViewModel: ObservableObject {
    @Published var faceDetected = false
    @Published var distanceOk   = false   // proxy: face area ratio within comfortable range
    @Published var faceBox: CGRect?       // normalized [0,1], top-left origin, nil if no face

    let camera = CameraService()
    private let detector  = FaceDetector()
    private let ciContext = CIContext()

    var canStart: Bool { faceDetected && distanceOk }

    func start() {
        camera.onFrame = { [weak self] pixelBuffer, _ in
            guard let self else { return }
            guard let cgImage = self.cgImage(from: pixelBuffer) else { return }
            let info = self.detector.detectFace(in: cgImage)
            let detected = info.count > 0
            // areaRatio = face bounding box fraction of frame; proxy for distance
            // too small (<0.04) = too far, too large (>0.40) = too close
            let areaOk = info.areaRatio > 0.04 && info.areaRatio < 0.40
            DispatchQueue.main.async {
                self.faceDetected = detected
                self.distanceOk   = detected && areaOk
                self.faceBox      = info.boundingBox
            }
        }
        camera.start()
    }

    func stop() {
        camera.onFrame = nil
        camera.stop()
    }

    private func cgImage(from pixelBuffer: CVPixelBuffer) -> CGImage? {
        let ci = CIImage(cvPixelBuffer: pixelBuffer)
        return ciContext.createCGImage(ci, from: ci.extent)
    }
}
