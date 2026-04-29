# GazeApp — Development Plan (ARKit Edition)
# Self-Contained Context Document for New Sessions

---

## 1. Project Overview

Research-grade iOS gaze-tracking app for iPhones with TrueDepth front camera (iPhone X+,
optimized for iPhone 16 Pro). No third-party dependencies. Apple frameworks only.

**Technology stack:**
- ARKit (`ARFaceTrackingConfiguration`, `ARFaceAnchor`) — gaze source
- SwiftUI — all UI, MVVM pattern
- Accelerate framework (BLAS/LAPACK) — polynomial calibration math
- AVFoundation (`AVAssetWriter`) — optional video recording
- Foundation / UIKit — file I/O, share sheet

**Target:** iOS 16+, real device only (TrueDepth required; Simulator not supported)

---

## 2. Xcode Project Setup

**Info.plist keys required:**
- `NSCameraUsageDescription` — required for ARKit camera access

**Xcode Capabilities required:**
- Add "ARKit" under Signing & Capabilities tab

**Deployment target:** iOS 16.0+

**No CocoaPods / SPM packages needed.**

---

## 3. Core Architecture

### 3.1 Gaze Pipeline

```
TrueDepth camera
  → ARSession (ARFaceTrackingConfiguration)
    → ARSessionDelegate.session(_:didUpdate anchors:)
      → ARFaceAnchor.leftEyeTransform / rightEyeTransform  (simd_float4x4, world space)
        → gazeAngles(from:)  →  face-local (pitch°, yaw°)
          → PolynomialCalibrator.predict()  →  normalized screen (x, y) ∈ [0,1]²
```

### 3.2 Why Face-Local Gaze Angles

`leftEyeTransform` and `rightEyeTransform` from ARKit are in **world space** — they
include head rotation. To isolate eyeball movement and cancel head pose:

1. Extract the 3×3 rotation matrix from `faceAnchor.transform` (upper-left of the 4×4)
2. Invert it by transposing (valid because rotation matrices are orthogonal)
3. For each eye: the gaze direction in world space = negative Z column of the eye transform
   (`-columns.2.xyz`)
4. Multiply each world-space gaze by the inverse face rotation → face-local gaze vector
5. Average left + right, normalize
6. Convert to angles:
   - `pitch = -asin(g.y) * (180/π)` — negative = looking up, positive = looking down
   - `yaw = atan2(g.x, -g.z) * (180/π)` — negative = left, positive = right

**Face-local axes:** x = person's right, y = up, z = toward camera

### 3.3 ARSession Singleton and Lifecycle — CRITICAL

`ARGazeService` is a **singleton** (`static let shared`) that owns one `ARSession`.

**The session starts once (in PreviewViewModel) and never stops between phases.**

**Why:** SwiftUI fires `onAppear` of the incoming view **BEFORE** `onDisappear` of the
outgoing view. So when navigating A→B:
1. B.onAppear fires → B's ViewModel.start() sets `ar.onGaze`
2. A.onDisappear fires → A's ViewModel.stop() runs

If stop() clears `ar.onGaze = nil`, it wipes B's freshly-set callback. This causes
zero data collection in the next phase (the "N/A validation" bug).

**Rule: stop() must NEVER touch AR callbacks. Only clear your own timers.**

The only exception: `LiveGazeViewModel.stop()` may nil its callbacks because it is
the last view in the chain and no other view registers callbacks after it.

**Session idempotency:** `ARGazeService.start()` has an `isRunning: Bool` guard — if
already running, the call is a no-op. This makes it safe to call `ar.start()` in every
ViewModel.start() as a safety net.

```
PreviewViewModel.start()     → ar.start() [boots session; isRunning = true]
PreviewViewModel.stop()      → ar.onFaceInfo = nil  [no ar.stop()]

CalibrationViewModel.start() → ar.onGaze = closure; ar.start() [no-op]
CalibrationViewModel.stop()  → invalidate timers only  [NO ar.onGaze = nil]

ValidationViewModel.start()  → ar.onGaze = closure; ar.start() [no-op]
ValidationViewModel.stop()   → invalidate timers only  [NO ar.onGaze = nil]

LiveGazeViewModel.start()    → ar.onGaze = closure; ar.onFaceDetected = closure
LiveGazeViewModel.stop()     → ar.onGaze = nil; ar.onFaceDetected = nil  [safe, last]
```

---

## 4. ARGazeService — Key Details

**Class:** `ARGazeService: NSObject, ARSessionDelegate`
**Pattern:** Singleton, `private override init()`

**Public callbacks (all optional closures, set/overridden by ViewModels):**
- `onGaze: ((Float, Float) -> Void)?` — `(pitch°, yaw°)`, dispatched to **main thread**,
  only called when face IS tracked
- `onFrame: ((CVPixelBuffer, CMTime) -> Void)?` — raw camera frame for video recording,
  called on **background thread** (ARKit's internal queue)
- `onFaceDetected: ((Bool) -> Void)?` — fires **only on state change** (tracked↔untracked).
  Does NOT fire on first frame if face is already tracked when a new ViewModel subscribes.
  Therefore `faceDetected` should initialize to `false` and wait for a state-change event.
- `onFaceInfo: ((Bool, Float) -> Void)?` — `(isTracked, distanceMeters)`, called
  **every frame** regardless of tracked state. Distance = `abs(faceAnchor.transform.columns.3.z)`

**Session property:** `private(set) var session = ARSession()` — exposed so `ARSCNView`
can share the same session for camera preview (no second ARSession).

**ARSessionDelegate methods used:**
- `session(_:didUpdate anchors:)` — main gaze/face data callback (per-frame)
- `session(_:didUpdate frame:)` — raw camera frame for `onFrame` callback
- `sessionWasInterrupted(_:)` — clears face tracked state, fires `onFaceDetected(false)`
- `session(_:didFailWithError:)` — log only

**start() implementation details:**
- Guard: `ARFaceTrackingConfiguration.isSupported && !isRunning`
- Sets `isRunning = true`
- Calls `session.run(config, options: [.resetTracking, .removeExistingAnchors])`
- `isLightEstimationEnabled = false` (not needed, saves resources)

**Capability check:** `static var isSupported: Bool { ARFaceTrackingConfiguration.isSupported }`

---

## 5. ARCameraPreview (Camera Feed in Preview)

To show the live camera feed without a second AVCaptureSession, use a `UIViewRepresentable`
wrapping `ARSCNView` pointed at `ARGazeService.shared.session`:

- Type: `struct ARCameraPreview: UIViewRepresentable`
- `makeUIView`: create `ARSCNView`, assign `view.session = ARGazeService.shared.session`,
  set `automaticallyUpdatesLighting = false`, `antialiasingMode = .none`,
  `rendersContinuously = true`
- `updateUIView`: empty (no updates needed)
- Used in PreviewView as `.ignoresSafeArea()` filling the full screen

---

## 6. ContentView — Navigation State Machine

Uses a simple `enum AppPhase` with a `@State private var phase: AppPhase` and a `switch`
in the body. No NavigationStack.

**AppPhase cases:**
- `.preview` → `PreviewView { phase = .calibration }`
- `.calibration` → `CalibrationView { session in phase = .validation(session) }`
- `.validation(CalibrationSession)` → `ValidationView(session:onProceed:onRecalibrate:)`
  - `onProceed`: `{ phase = .experiment(session) }`
  - `onRecalibrate`: `{ phase = .calibration }`
- `.experiment(CalibrationSession)` → `ExperimentView(session:) { phase = .export }`
- `.export` → `ExportView { phase = .preview }`

---

## 7. Data Models

### CalibrationPoint (struct)
- `pointIndex: Int`
- `targetX: Float` — normalized screen x [0,1]
- `targetY: Float` — normalized screen y [0,1]
- `pitchSamples: [Float]` — face-local pitch° collected during this point's 3s window
- `yawSamples: [Float]` — face-local yaw° collected during this point's 3s window
- `timestamp: Date`
- Computed: `averagePitch/averageYaw` (raw mean, for debug)
- Computed: `filteredAveragePitch/filteredAverageYaw` (used for calibration fit)

**filteredMean algorithm:**
1. Drop first 25% of samples (eye saccade/settling period)
2. Compute mean of remaining samples
3. If ≥4 samples remain: compute σ, reject samples where `|x - mean| > 1.5σ`
4. Return mean of cleaned set (fall back to unfiltered if all rejected)

### CalibrationSession (struct)
- `sessionID: UUID` — auto-generated
- `deviceModel: String` — `UIDevice.current.model`
- `startTime: Date`
- `points: [CalibrationPoint]`
- `polynomialParams: PolynomialParams?` — nil until calibration fit completes

### PolynomialParams (struct, Codable)
- `weightsX: [Float]` — 6 coefficients: `[w0, w1, w2, w3, w4, w5]`
- `weightsY: [Float]` — 6 coefficients
- Prediction formula: `screenX = w0 + w1*p + w2*y + w3*p² + w4*p*y + w5*y²`
  where p = pitch°, y = yaw°

---

## 8. PolynomialCalibrator — Key Details

**Class:** `PolynomialCalibrator` (not a singleton; each ViewModel creates its own instance)

**Features vector (6 elements):** `[1.0, pitch, yaw, pitch², pitch*yaw, yaw²]`

**fit(points:) → PolynomialParams?:**
- Requires at least 6 points (= nFeatures)
- Uses `filteredAveragePitch` / `filteredAverageYaw` from each CalibrationPoint
- Returns nil if any point has no filtered average (insufficient samples)
- Builds design matrix X (n×6) and target vectors tX, tY
- Calls `ridgeSolve` independently for X weights and Y weights

**ridgeSolve algorithm (ridge regression, α=1.0):**
1. Compute `A = Xᵀ·X` using `cblas_sgemm` (Accelerate, row-major)
2. Add `α` to diagonal of A (ridge regularization)
3. Compute `b = Xᵀ·y` using `cblas_sgemv`
4. Solve `A·w = b` using LAPACK `sgesv_` (requires column-major conversion first)
5. Returns weight vector if `sgesv_` info == 0, else nil

**predict(pitch:yaw:params:) → (x: Float, y: Float):**
- Computes dot product of features with weightsX and weightsY
- Clamps result to [0, 1] for both x and y

---

## 9. Per-Phase View and ViewModel Details

### Phase 1: Preview

**PreviewViewModel (ObservableObject):**
- `@Published faceDetected: Bool = false`
- `@Published distanceOk: Bool = false`
- `var canStart: Bool { faceDetected && distanceOk }`
- `start()`: sets `ar.onFaceInfo`, calls `ar.start()`
- `stop()`: sets `ar.onFaceInfo = nil` only

**PreviewView:**
- Full-screen `ARCameraPreview` as background
- Bottom overlay: status rows (checkmark/warning icon + text) + "Start Calibration" button
- Button disabled when `!canStart`
- `.onAppear { viewModel.start() }` / `.onDisappear { viewModel.stop() }`

---

### Phase 2: Calibration

**CalibrationViewModel (ObservableObject):**

Published state:
- `currentPointIndex: Int`
- `isCountingDown: Bool` — true during 1.5s pre-countdown
- `preCountdown: Int` — counts 3→2→1 (drives ring fill animation, NOT displayed as text)
- `countdown: Double` — seconds remaining in collection window (3.0→0)
- `isCollecting: Bool`
- `waitingForTap: Bool`
- `isComplete: Bool`
- `session: CalibrationSession?` — set when calibration finishes

Per-point state machine:
1. `beginPoint(at:)`: set `preCountdown=3`, `isCountingDown=true`, start pre-timer
2. Pre-timer: fires every **0.5s**, decrements `preCountdown`, stops when `preCountdown≤0`
   → calls `startCollection()`
3. `startCollection()`: set `isCollecting=true`, start collect-timer (fires every 0.05s)
4. Collect-timer: updates `countdown`, appends pitch/yaw when `isCollecting`, stops after 3s
   → sets `waitingForTap=true`
5. `advancePoint()`: called on tap, moves to next point or calls `finishCalibration()`
6. `finishCalibration()`: calls `calibrator.fit(points:)`, stores result in `session`,
   sets `isComplete=true`

`start()`: sets `ar.onGaze` callback (appends to `currentPoint` when `isCollecting`),
calls `ar.start()`, delays 0.6s before `beginPoint(at: 0)`

`stop()`: invalidates both timers only — **does NOT touch ar.onGaze**

**CalibrationView:**
- `GeometryReader` full screen, black background
- Progress label top-center: "Calibration N / 12"
- `CalibrationDotView` positioned at `(pos.x * geo.width, pos.y * geo.height)`
  with `.animation(.easeInOut(duration: 0.25), value: currentPointIndex)`
- Tap gesture on background → `viewModel.advancePoint()`
- "Tap anywhere to continue" label shown when `waitingForTap`
- `.onChange(of: viewModel.isComplete)` → calls `onComplete(session)` when true

**CalibrationDotView (private struct, stateful):**
- Ring size: `(CalibrationConfig.dotRadius + 10) * 2` pt
- Three ring layers stacked:
  1. Background ring (white 20% opacity, always visible)
  2. Pre-countdown ring (white 55% opacity, shown only when `isCountingDown`):
     - Fills from 0 to `(3 - preCountdown) / 3.0` using `.animation(.linear(duration:0.5), value: preCountdown)`
     - No number shown — purely visual
  3. Collection progress ring (green, shown when `isCollecting || waitingForTap`):
     - `.trim(from: 0, to: isCollecting ? collectionProgress : 1.0)`
     - Color: green when collecting, green 40% opacity when waitingForTap
- Center dot: white (dimmed to 40% opacity when `isCountingDown`), turns green when `waitingForTap`
- Pulse animation: `@State private var pulse: Bool`. When `isCollecting` becomes true:
  `withAnimation(.easeInOut(duration:0.5).repeatForever(autoreverses:true)) { pulse = true }`.
  When false: use `withTransaction` with `disablesAnimations = true` to force-stop.
- Number inside dot: only shown during `isCollecting`, displays `max(1, Int(ceil(countdown)))`
  with `.contentTransition(.numericText(countsDown: true))`

---

### Phase 3: Validation

**ValidationViewModel (ObservableObject):**
- Same timer state machine as CalibrationViewModel
- Collects `currentSamples: [(pitch: Float, yaw: Float)]` (reset each point)
- After each point's collection: `computePointError()` → averages pitch/yaw, calls
  `calibrator.predict()`, computes Euclidean distance to target in normalized coords,
  appends to `pointErrors: [Float]` (appends `.nan` if no samples or no params)
- `finishValidation()`: filters out `.nan` from `pointErrors`, sets `averageError`
  (`.nan` if all are invalid), sets `isComplete = true`
- `stop()`: invalidates timers only — **does NOT touch ar.onGaze**

**ValidationView structure:**
- Outer view: switches between `ValidationCollectionView` (when `!isComplete`) and
  `ValidationResultsView` (when `isComplete`)
- `.onAppear { viewModel.start() }` / `.onDisappear { viewModel.stop() }` on outer view

**ValidationResultsView:**
- Large number showing `averageError * 100`% or "N/A" if `.isNaN`
- Quality verdict enum: Good (<5%), Acceptable (5-10%), Poor (≥10%), noData (NaN)
- Per-point error bars (PointErrorRow): bar width = `min(error * 5, 1.0)` of available width
- Three buttons:
  - "Proceed to Experiment" — disabled if quality is .poor or .noData
  - "Live Gaze Preview" — opens LiveGazeView via `.fullScreenCover`
  - "Recalibrate" — calls `onRecalibrate`

---

### Phase 4: Live Gaze Preview

**LiveGazeViewModel (private class, ObservableObject — defined inside ValidationView.swift):**
- `@Published gazePoint: CGPoint?`
- `@Published faceDetected: Bool = false`
- Debug: `rawPitch, rawYaw: Float`, `rawPred: CGPoint`, `pitchMin/Max, yawMin/Max: Float`
- EMA smoothing: α = 0.2. Initialize `smoothX/Y = 0.5` on first frame (`initialized` flag)
- `start()`: sets `ar.onFaceDetected` and `ar.onGaze`, calls `ar.start()` (no-op)
- `stop()`: sets both `ar.onFaceDetected = nil` and `ar.onGaze = nil` (safe — last in chain)

**LiveGazeView (private struct — defined inside ValidationView.swift):**
- Presented via `.fullScreenCover(isPresented: $showingLivePreview)`
- Full screen black canvas + `GridOverlay` (subtle thirds lines, white 6% opacity)
- `GazeDot`: two concentric circles, cyan, outer 44pt (25% opacity), inner 14pt (solid)
- Gaze dot positioned at `(pt.x * geo.width, pt.y * geo.height)` with `.animation(.linear(duration:0.05))`
- "No face detected" label when `!faceDetected` (note: starts false until face state changes)
- Debug panel toggled by ladybug button; shows pitch/yaw with range [min…max] and Δ
- X button → `dismiss()`

---

### Phase 5: Experiment (NOT YET IMPLEMENTED — stub only)

**Planned design:**
- `ExperimentViewModel` takes `CalibrationSession` in init
- Uses `ar.onGaze` to log `(pitch, yaw, predX, predY, timestamp)` entries to an array
- Uses `ar.onFrame` to pass `CVPixelBuffer` frames to `VideoRecorder`
- `VideoRecorder`: wraps `AVAssetWriter` + `AVAssetWriterInput` (H.264, 1920×1080)
  - `start()`: creates writer at given URL
  - `append(_: CMSampleBuffer)`: writes frame when `isReadyForMoreMediaData`
  - `stop(completion:)`: calls `videoInput.markAsFinished()` + `writer.finishWriting`
  - Note: needs `writer.startSession(atSourceTime:)` called on the first appended frame
- `stop()` in ViewModel: finalizes VideoRecorder, flushes gaze log to JSON/CSV
- Hands data off to Export phase via callback

**Current state:** ExperimentView shows placeholder text + "Done" button only.

---

### Phase 6: Export (NOT YET IMPLEMENTED — stub only)

**Planned design:**
- Receives session data from Experiment phase (file URLs for video + gaze log)
- Lists files with individual share buttons
- "Share All" via `UIActivityViewController(activityItems: [urls])`
- `ExportService` (already partially implemented):
  - `saveCalibrationParams(_ params: PolynomialParams, to directory: URL)` — JSON encode,
    write to `calibration_params.json`
  - `export(sessionDirectory: URL, from viewController: UIViewController)` — share sheet
  - Still needed: `saveGazeLog(entries:to:)` writing CSV, `saveSessionMetadata`
- "New Session" → `onReset()` callback → `phase = .preview` in ContentView

**Current state:** ExportView shows placeholder text + "New Session" button only.

---

## 10. VideoRecorder — Key Details

**Class:** `VideoRecorder`, initialized with output `URL`

**Internal:** `AVAssetWriter` + `AVAssetWriterInput`
- Codec: `AVVideoCodecType.h264`, size: 1920×1080
- `input.expectsMediaDataInRealTime = true`
- Transform: `CGAffineTransform(rotationAngle: .pi / 2)` — rotates portrait video upright
- `writer.startWriting()` called in `start()`; `writer.startSession(atSourceTime:)` called
  on first `append()` call using the frame's presentation timestamp

**append(_ sampleBuffer: CMSampleBuffer):** checks `isReadyForMoreMediaData` before appending

**Integration with ARKit:** `ARGazeService.onFrame` provides `CVPixelBuffer` + `CMTime`.
To create a `CMSampleBuffer` from a `CVPixelBuffer` for `VideoRecorder.append()`, use
`CMSampleBufferCreateReadyWithImageBuffer` (or create via `AVAssetWriterInputPixelBufferAdaptor`
which is simpler and avoids the CMSampleBuffer creation step).

---

## 11. Constants Reference

**CalibrationConfig:**
- `pointCount = 12`
- `pointDuration = 3.0` (seconds of collection per point)
- `dotRadius = 15` pt (CGFloat)
- `points`: 12 normalized (x,y) positions:
  ```
  (0.15, 0.12), (0.50, 0.12), (0.85, 0.12),
  (0.15, 0.38), (0.50, 0.38), (0.85, 0.38),
  (0.15, 0.62), (0.50, 0.62), (0.85, 0.62),
  (0.15, 0.80), (0.50, 0.80), (0.85, 0.80)
  ```

**ValidationConfig:**
- `pointCount = 5`
- `pointDuration = 3.0`
- `points`: `(0.25,0.25), (0.75,0.50), (0.50,0.75), (0.30,0.60), (0.70,0.30)`

**Pre-countdown:** 3 ticks × 0.5s timer = 1.5s total. `preCountdown` starts at 3,
decrements each tick. Drives ring fill: `progress = (3 - preCountdown) / 3.0`.
NOT displayed as a number — only the ring animates.

**Collection timer interval:** 0.05s (20 Hz UI update for smooth countdown display)

**ARKit frame rate:** ~30 Hz → ~90 gaze samples per 3s collection window

---

## 12. Implementation Status

| Phase | Status | Notes |
|-------|--------|-------|
| 0 — Permissions / capability check | Not started | Launches directly into Preview |
| 1 — Preview (face + distance check) | **Complete** | |
| 2 — Calibration | **Complete** | 12 points, tap-to-advance, 1.5s pre-countdown |
| 3 — Validation | **Complete** | 5 points, per-point error, results screen |
| 4 — Live Gaze Preview | **Complete** | EMA smoothed dot, debug panel |
| 5 — Experiment | Stub only | Needs full implementation |
| 6 — Export | Stub only | Needs full implementation |

**Files to DELETE (legacy MobileGaze/ONNX pipeline, no longer referenced):**
- `Services/CameraService.swift` — AVCaptureSession RGB pipeline
- `Services/FaceDetector.swift` — Vision face landmark detection
- `Services/GazeEstimator.swift` — CoreML MobileGaze inference
- `Services/FaceNormalizer.swift` — 2D similarity transform for face crops
- `MobileGaze.mlpackage/` — the CoreML model bundle

**Constants to clean up:** `GazeConfig` enum in `Constants.swift` is leftover from the
old MobileGaze pipeline (`bins`, `binWidth`, `imageMean`, etc.) — can be deleted.

---

## 13. Known Accuracy Factors & Research Notes

- **Expected accuracy on iPhone 16 Pro:** ~5–10% of screen width at typical holding
  distance (~40 cm). Suitable for region-of-interest research, not fine reading studies.
- **Head movement during calibration:** Acceptable — face-local angles remove head pose.
  However, calibrating at extreme head tilts reduces angular range covered.
- **Distance stability:** Calibration assumes roughly fixed screen-to-eye distance.
  Large distance changes after calibration degrade accuracy.
- **Sample quality:** `filteredMean` drops first 25% (saccade) + 1.5σ outliers.
  Longer `pointDuration` and more points improve fit robustness.
- **Polynomial degree:** Degree-2 (6 features) is a practical balance — higher degrees
  risk overfitting with only 12 calibration points.
