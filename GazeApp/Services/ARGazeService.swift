import ARKit
import CoreMedia

/// Singleton that owns the ARSession for face tracking.
/// Replaces CameraService + FaceDetector + GazeEstimator throughout the app.
///
/// Gaze angles are computed in **face-local space** from leftEyeTransform /
/// rightEyeTransform, so head rotation is automatically removed — only
/// eye-ball movement contributes to the output.
class ARGazeService: NSObject {

    static let shared = ARGazeService()

    // MARK: - Public callbacks (set before calling start())

    /// (pitch°, yaw°) — face-local gaze, called on the main thread.
    var onGaze: ((Float, Float) -> Void)?

    /// Raw camera frame for video recording, called on a background thread.
    var onFrame: ((CVPixelBuffer, CMTime) -> Void)?

    /// Face detected / lost, called on the main thread.
    var onFaceDetected: ((Bool) -> Void)?

    /// (isTracked, distanceMeters) for distance checks, called on the main thread.
    var onFaceInfo: ((Bool, Float) -> Void)?

    /// Expose the session so ARSCNView can render the camera feed.
    private(set) var session = ARSession()

    static var isSupported: Bool { ARFaceTrackingConfiguration.isSupported }

    // MARK: - Private

    private var isRunning  = false
    private var wasTracked = false

    private override init() {
        super.init()
        session.delegate = self
    }

    // MARK: - Public API

    /// Starts the AR session once. Subsequent calls are no-ops while already running.
    func start() {
        guard ARGazeService.isSupported, !isRunning else { return }
        isRunning = true
        let config = ARFaceTrackingConfiguration()
        config.isLightEstimationEnabled = false
        session.run(config, options: [.resetTracking, .removeExistingAnchors])
    }

    /// Fully pauses the AR session. Only call this when leaving the entire gaze pipeline.
    func stop() {
        guard isRunning else { return }
        isRunning = false
        session.pause()
        if wasTracked {
            wasTracked = false
            onFaceDetected?(false)
        }
    }

    // MARK: - Gaze computation

    /// Compute average (pitch°, yaw°) in face-local space from both eye transforms.
    /// Transforms eyes to face-local space so head rotation is cancelled out.
    private func gazeAngles(from faceAnchor: ARFaceAnchor) -> (pitch: Float, yaw: Float) {
        // Rotation part of the face anchor (upper-left 3×3); its transpose = inverse.
        let fc = faceAnchor.transform
        let faceRot = float3x3(
            simd_float3(fc.columns.0.x, fc.columns.0.y, fc.columns.0.z),
            simd_float3(fc.columns.1.x, fc.columns.1.y, fc.columns.1.z),
            simd_float3(fc.columns.2.x, fc.columns.2.y, fc.columns.2.z)
        )
        let faceRotInv = faceRot.transpose   // valid for orthogonal matrices

        // World-space gaze for each eye (each eye looks along its local –Z axis)
        func worldGaze(_ m: simd_float4x4) -> simd_float3 {
            simd_float3(-m.columns.2.x, -m.columns.2.y, -m.columns.2.z)
        }

        // Transform to face-local space
        let leftLocal  = faceRotInv * worldGaze(faceAnchor.leftEyeTransform)
        let rightLocal = faceRotInv * worldGaze(faceAnchor.rightEyeTransform)
        let g = simd_normalize((leftLocal + rightLocal) * 0.5)

        // Face-local axes: x → person's right, y → up, z → toward camera
        // Screen convention: looking right → larger screenX, looking down → larger screenY
        let pitch = -asin(max(-1, min(1, g.y))) * (180 / .pi)   // up = −, down = +
        let yaw   =  atan2(g.x, -g.z)           * (180 / .pi)   // right = +
        return (pitch: pitch, yaw: yaw)
    }
}

// MARK: - ARSessionDelegate

extension ARGazeService: ARSessionDelegate {

    func session(_ session: ARSession, didUpdate anchors: [ARAnchor]) {
        guard let face = anchors.compactMap({ $0 as? ARFaceAnchor }).first else { return }

        let tracked  = face.isTracked
        let (p, y)   = tracked ? gazeAngles(from: face) : (0, 0)
        let distance = abs(face.transform.columns.3.z)  // metres from camera

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if tracked != self.wasTracked {
                self.wasTracked = tracked
                self.onFaceDetected?(tracked)
            }
            if tracked {
                self.onGaze?(p, y)
            }
            self.onFaceInfo?(tracked, distance)
        }
    }

    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        let t = CMTime(seconds: frame.timestamp, preferredTimescale: 600)
        onFrame?(frame.capturedImage, t)
    }

    func sessionWasInterrupted(_ session: ARSession) {
        DispatchQueue.main.async { [weak self] in
            self?.wasTracked = false
            self?.onFaceDetected?(false)
        }
    }

    func session(_ session: ARSession, didFailWithError error: Error) {
        print("[ARGazeService] \(error.localizedDescription)")
    }
}
