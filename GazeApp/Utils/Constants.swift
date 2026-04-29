import Foundation
import CoreGraphics

enum GazeConfig {
    static let bins: Int = 90
    static let binWidth: Float = 4.0
    static let angle: Float = 180.0
    static let inputSize: Int = 448
    static let imageMean: [Float] = [0.485, 0.456, 0.406]
    static let imageStd:  [Float] = [0.229, 0.224, 0.225]
}

enum CalibrationConfig {
    static let pointCount: Int = 16
    /// Seconds of recording per calibration point (auto-advances, no tap needed).
    static let pointDuration: Double = 10.0
    /// Brief pause (s) between points so the eye can move to the next dot.
    static let transitionDelay: Double = 0.5
    static let dotRadius: CGFloat = 18

    // 4×4 grid, normalized (x, y) in portrait layout.
    // Y: 0.08–0.92 (full vertical coverage); X: 0.12–0.88 (full horizontal coverage).
    static let points: [(x: Double, y: Double)] = [
        (0.12, 0.08), (0.38, 0.08), (0.62, 0.08), (0.88, 0.08),
        (0.12, 0.36), (0.38, 0.36), (0.62, 0.36), (0.88, 0.36),
        (0.12, 0.64), (0.38, 0.64), (0.62, 0.64), (0.88, 0.64),
        (0.12, 0.92), (0.38, 0.92), (0.62, 0.92), (0.88, 0.92),
    ]

    static let fixationLetters = Array("ACEFHJKLMNPRSTUY")
}

enum ValidationConfig {
    static let pointCount: Int = 9
    /// Same duration as calibration for consistency.
    static let pointDuration: Double = 10.0
    static let transitionDelay: Double = 0.5
    static let dotRadius: CGFloat = 18

    // 3×3 grid positioned at midpoints between the 4×4 calibration grid cells.
    // These points are deliberately different from calibration points to test generalisation.
    static let points: [(x: Double, y: Double)] = [
        (0.25, 0.22), (0.50, 0.22), (0.75, 0.22),
        (0.25, 0.50), (0.50, 0.50), (0.75, 0.50),
        (0.25, 0.78), (0.50, 0.78), (0.75, 0.78),
    ]
}

enum CameraConfig {
    static let frameRate: Int32 = 30
}
