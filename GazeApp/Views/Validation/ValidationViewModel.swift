import Foundation
import Combine
import UIKit

class ValidationViewModel: ObservableObject {
    @Published var currentPointIndex = 0
    @Published var fixationLetter: String = "A"
    @Published var countdown: Double = ValidationConfig.pointDuration
    @Published var isCollecting = false
    @Published var isComplete = false

    private let session: CalibrationSession
    private let camera = CameraService()
    private var logger: EventLogger?
    private var collectTimer: Timer?
    private var startTime: Date?
    private var collectTick = 0

    private lazy var screenInfo: (w: Int, h: Int, scale: CGFloat) = {
        let b = UIScreen.main.bounds
        let s = UIScreen.main.scale
        return (Int(b.width * s), Int(b.height * s), s)
    }()

    init(session: CalibrationSession) {
        self.session = session
    }

    func start() {
        logger = EventLogger(
            url: session.validationEventsURL,
            header: "elapsed_ms,event_type,point_index,target_x_norm,target_y_norm," +
                    "target_x_px,target_y_px,screen_w_px,screen_h_px,dot_radius_px,fixation_letter"
        )

        camera.start()

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            guard let self else { return }
            self.camera.lockSettings()
            self.camera.startRecording(to: self.session.validationVideoURL)
            self.logger?.markStart()
            let (w, h, sc) = self.screenInfo
            let dr = Int(ValidationConfig.dotRadius * sc)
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
        guard index < ValidationConfig.pointCount else {
            finishValidation()
            return
        }

        let pos = ValidationConfig.points[index]
        currentPointIndex = index
        fixationLetter    = String(CalibrationConfig.fixationLetters.randomElement()!)
        countdown         = ValidationConfig.pointDuration
        isCollecting      = true
        startTime         = Date()
        collectTick       = 0

        let (w, h, sc) = screenInfo
        let dr   = Int(ValidationConfig.dotRadius * sc)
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
        if collectTick % 10 == 0 {
            fixationLetter = String(CalibrationConfig.fixationLetters.randomElement()!)
        }

        let elapsed = Date().timeIntervalSince(startTime ?? Date())
        countdown = max(0, ValidationConfig.pointDuration - elapsed)

        if elapsed >= ValidationConfig.pointDuration {
            collectTimer?.invalidate()
            collectTimer = nil
            isCollecting = false
            DispatchQueue.main.asyncAfter(deadline: .now() + ValidationConfig.transitionDelay) { [weak self] in
                guard let self else { return }
                self.beginPoint(at: self.currentPointIndex + 1)
            }
        }
    }

    private func finishValidation() {
        let (w, h, sc) = screenInfo
        let dr = Int(ValidationConfig.dotRadius * sc)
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
