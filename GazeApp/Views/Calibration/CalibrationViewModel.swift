import Foundation
import Combine
import UIKit

class CalibrationViewModel: ObservableObject {
    @Published var currentPointIndex = 0
    @Published var fixationLetter: String = "A"
    @Published var countdown: Double = CalibrationConfig.pointDuration
    @Published var isCollecting = false
    @Published var isComplete = false

    private(set) var session: CalibrationSession?

    private let camera = CameraService()
    private var logger: EventLogger?
    private var collectTimer: Timer?
    private var startTime: Date?
    private var collectTick = 0

    // Screen info computed once and reused in every log row
    private lazy var screenInfo: (w: Int, h: Int, scale: CGFloat) = {
        let b = UIScreen.main.bounds
        let s = UIScreen.main.scale
        return (Int(b.width * s), Int(b.height * s), s)
    }()

    func start() {
        let s = CalibrationSession.createNew()
        session = s

        logger = EventLogger(
            url: s.calibrationEventsURL,
            header: "elapsed_ms,event_type,point_index,target_x_norm,target_y_norm," +
                    "target_x_px,target_y_px,screen_w_px,screen_h_px,dot_radius_px,fixation_letter"
        )

        camera.start()

        // Give the camera 1s to auto-expose/focus, then lock + begin recording
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            guard let self else { return }
            self.camera.lockSettings()
            self.camera.startRecording(to: s.calibrationVideoURL)
            self.logger?.markStart()
            let (w, h, sc) = self.screenInfo
            let dr = Int(CalibrationConfig.dotRadius * sc)
            self.logger?.log("0,session_start,-1,-,-,-,-,\(w),\(h),\(dr),-")
            self.beginPoint(at: 0)
        }
    }

    func stop() {
        collectTimer?.invalidate()
        collectTimer = nil
        camera.stopRecording { _ in }
        camera.stop()
        logger?.save()
    }

    // MARK: - Private

    private func beginPoint(at index: Int) {
        guard index < CalibrationConfig.pointCount else {
            finishCalibration()
            return
        }

        let pos = CalibrationConfig.points[index]
        currentPointIndex = index
        fixationLetter    = String(CalibrationConfig.fixationLetters.randomElement()!)
        countdown         = CalibrationConfig.pointDuration
        isCollecting      = true
        startTime         = Date()
        collectTick       = 0

        // Log point_start
        let (w, h, sc) = screenInfo
        let dr   = Int(CalibrationConfig.dotRadius * sc)
        let txpx = Int(pos.x * Double(w))
        let typx = Int(pos.y * Double(h))
        let ms   = logger?.elapsedMs() ?? 0
        logger?.log("\(ms),point_start,\(index)," +
                    "\(String(format:"%.4f",pos.x)),\(String(format:"%.4f",pos.y))," +
                    "\(txpx),\(typx),\(w),\(h),\(dr),\(fixationLetter)")

        collectTimer?.invalidate()
        collectTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            self?.onCollectTick()
        }
    }

    private func onCollectTick() {
        collectTick += 1
        // Rotate fixation letter every 10 ticks (0.5 s)
        if collectTick % 10 == 0 {
            fixationLetter = String(CalibrationConfig.fixationLetters.randomElement()!)
        }

        let elapsed = Date().timeIntervalSince(startTime ?? Date())
        countdown = max(0, CalibrationConfig.pointDuration - elapsed)

        if elapsed >= CalibrationConfig.pointDuration {
            collectTimer?.invalidate()
            collectTimer = nil
            isCollecting = false
            // Brief pause so the dot shows "done" state before the next one appears
            DispatchQueue.main.asyncAfter(deadline: .now() + CalibrationConfig.transitionDelay) { [weak self] in
                guard let self else { return }
                self.beginPoint(at: self.currentPointIndex + 1)
            }
        }
    }

    private func finishCalibration() {
        let (w, h, sc) = screenInfo
        let dr = Int(CalibrationConfig.dotRadius * sc)
        let ms = logger?.elapsedMs() ?? 0
        logger?.log("\(ms),session_end,-1,-,-,-,-,\(w),\(h),\(dr),-")

        camera.stopRecording { [weak self] _ in
            self?.camera.stop()
        }
        logger?.save()

        DispatchQueue.main.async { [weak self] in
            self?.isComplete = true
        }
    }
}
