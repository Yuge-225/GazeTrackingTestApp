import Foundation
import UIKit

/// Represents one data-collection session.
/// All recorded files live inside `directory`.
struct CalibrationSession {
    let sessionID: UUID
    let directory: URL

    // MARK: - Known file paths inside the session directory

    var calibrationVideoURL:  URL { directory.appendingPathComponent("calibration.mp4") }
    var calibrationEventsURL: URL { directory.appendingPathComponent("calibration_events.csv") }
    var validationVideoURL:   URL { directory.appendingPathComponent("validation.mp4") }
    var validationEventsURL:  URL { directory.appendingPathComponent("validation_events.csv") }
    var experimentVideoURL:   URL { directory.appendingPathComponent("experiment.mp4") }
    var experimentEventsURL:  URL { directory.appendingPathComponent("experiment_events.csv") }
    var metadataURL:          URL { directory.appendingPathComponent("metadata.json") }

    // MARK: - Factory

    /// Creates a new session directory under Documents/Sessions/ and writes metadata.json.
    static func createNew() -> CalibrationSession {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let sessionsDir = docs.appendingPathComponent("Sessions", isDirectory: true)

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        let uid = UUID()
        let dirName = "session_\(formatter.string(from: Date()))_\(uid.uuidString.prefix(8))"
        let sessionDir = sessionsDir.appendingPathComponent(dirName, isDirectory: true)

        try? FileManager.default.createDirectory(at: sessionDir,
                                                  withIntermediateDirectories: true)

        let session = CalibrationSession(sessionID: uid, directory: sessionDir)
        session.writeMetadata()
        return session
    }

    // MARK: - Metadata

    func writeMetadata() {
        let screen = UIScreen.main.bounds
        let scale  = UIScreen.main.scale
        let meta: [String: Any] = [
            "session_id":       sessionID.uuidString,
            "device_model":     UIDevice.current.model,
            "ios_version":      UIDevice.current.systemVersion,
            "camera_resolution": "1920x1080",
            "camera_fps":       CameraConfig.frameRate,
            "screen_width_pt":  screen.width,
            "screen_height_pt": screen.height,
            "screen_scale":     scale,
            "screen_width_px":  Int(screen.width  * scale),
            "screen_height_px": Int(screen.height * scale),
            "created_at":       ISO8601DateFormatter().string(from: Date()),
        ]
        if let data = try? JSONSerialization.data(withJSONObject: meta, options: .prettyPrinted) {
            try? data.write(to: metadataURL)
        }
    }
}
