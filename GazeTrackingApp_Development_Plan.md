# Gaze Tracking iOS Application Development Report

## Project Overview

### Research Background

This project aims to develop an iOS application for eye-tracking research related to eating disorders (specifically anorexia nervosa). The application tracks users' gaze patterns while viewing short-form videos, analyzing their attention distribution across specific body regions.

### Target Device Specifications

| Specification | Details |
|---------------|---------|
| Device | iPhone 16 Pro |
| Front Camera | 12 Megapixels TrueDepth Camera |
| Video Recording | 4K resolution at 60 frames per second (maximum) |
| Recommended Setting | 1080p resolution at 30 frames per second |
| Screen Orientation | Portrait mode (simulating TikTok environment) |
| Screen Resolution | 2622 × 1206 pixels (logical resolution: 393 × 852 points at 3x scale) |

### Application Pipeline

The application follows a linear pipeline with five sequential stages:

```
┌──────────┐    ┌─────────────┐    ┌────────────┐    ┌────────────┐    ┌──────────┐
│ Preview  │ →  │ Calibration │ →  │ Validation │ →  │ Experiment │ →  │  Export  │
│          │    │ (12 points) │    │(dual video)│    │(upload+play│    │          │
└──────────┘    └─────────────┘    └────────────┘    └────────────┘    └──────────┘
     │                │                  │                 │                │
     │                │                  │                 │                │
     ▼                ▼                  ▼                 ▼                ▼
  Face            Collect           Generate          Upload Video      Package
  Detection       Gaze Data         User Video        → Full-Screen     Files
  + Tap to        + Fit Model       + Log Video       Playback +
  Start           (auto-advance)    → User Decision   Record Face
                                    (proceed/redo)                          │
                                                                            ▼
                                                              ┌─────────────────────┐
                                                              │  Computer Analysis  │
                                                              │  (Offline Processing)│
                                                              └─────────────────────┘
```

### Model Deployment Strategy

| Module | Requires ML Model | Reason |
|--------|-------------------|--------|
| Preview | No | Uses Apple Vision framework for face detection (built-in) |
| Calibration | Yes | Real-time inference to collect pitch/yaw during recording |
| Validation | Yes | Real-time inference to verify calibration accuracy |
| Experiment | No | Recording only, no inference required |
| Export | No | File packaging only |

The Core ML model (converted from MobileGaze) is only deployed for Calibration and Validation stages. During the Experiment stage, the application only records video. All subsequent inference is performed offline on a computer, allowing the use of more complex models without performance constraints.

---

## Module 1: Preview

### Purpose

The Preview module serves as the entry point where users confirm that experimental conditions are met before proceeding to calibration.

### User Interface Design

```
┌─────────────────────────────┐
│       Gaze Tracking         │
│          Study              │
├─────────────────────────────┤
│                             │
│   ┌─────────────────────┐   │
│   │                     │   │
│   │   Front Camera      │   │
│   │   Live Preview      │   │
│   │                     │   │
│   │   [Face Detection   │   │
│   │    Bounding Box]    │   │
│   │                     │   │
│   └─────────────────────┘   │
│                             │
│   ✓ Face detected           │
│   ✓ Adequate lighting       │
│   ⚠ Please hold steady      │
│                             │
│   ┌─────────────────────┐   │
│   │   Start Calibration │   │
│   └─────────────────────┘   │
│                             │
└─────────────────────────────┘
```

### Validation Checks

| Check Item | Condition | User Prompt |
|------------|-----------|-------------|
| Face Detection | Exactly 1 face detected | "Please ensure your face is centered in the frame" |
| Face Size | Face occupies 30%-70% of frame | "Please adjust the device distance" |
| Lighting | Adequate brightness level | "Insufficient lighting, please adjust your environment" |
| Stability | Optional gyroscope check | "Please hold the device steady" |

### Technical Implementation

- **Camera Access**: AVFoundation framework using AVCaptureSession
- **Face Detection**: Apple Vision framework using VNDetectFaceRectanglesRequest
- **User Interface**: SwiftUI

---

## Module 2: Calibration

### Purpose

The Calibration module collects gaze data as users fixate on 12 screen locations, then fits a polynomial mapping function to convert gaze angles to screen coordinates.

### 12-Point Layout Design

The calibration points are arranged in a 3-column by 4-row grid optimized for portrait orientation:

```
Portrait Layout (393 × 852 points)
Margin: 10% on each edge

Column:     1          2          3
          (39pt)    (197pt)    (354pt)
            │          │          │
Row 1 ─────●──────────●──────────●───── (85pt)
            │          │          │
Row 2 ─────●──────────●──────────●───── (315pt)
            │          │          │
Row 3 ─────●──────────●──────────●───── (537pt)
            │          │          │
Row 4 ─────●──────────●──────────●───── (767pt)
            │          │          │

Total: 12 calibration points
```

### Calibration Point Coordinates

| Point Index | X (Normalized) | Y (Normalized) | X (Points) | Y (Points) |
|-------------|----------------|----------------|------------|------------|
| 1 | 0.10 | 0.10 | 39 | 85 |
| 2 | 0.50 | 0.10 | 197 | 85 |
| 3 | 0.90 | 0.10 | 354 | 85 |
| 4 | 0.10 | 0.37 | 39 | 315 |
| 5 | 0.50 | 0.37 | 197 | 315 |
| 6 | 0.90 | 0.37 | 354 | 315 |
| 7 | 0.10 | 0.63 | 39 | 537 |
| 8 | 0.50 | 0.63 | 197 | 537 |
| 9 | 0.90 | 0.63 | 354 | 537 |
| 10 | 0.10 | 0.90 | 39 | 767 |
| 11 | 0.50 | 0.90 | 197 | 767 |
| 12 | 0.90 | 0.90 | 354 | 767 |

### Calibration Start Interaction

After completing Module 1 (Preview), the user is presented with a ready screen. The user must **tap the screen once** to confirm and begin the calibration process. This single tap initiates the first calibration point.

After the first point is completed, all subsequent calibration points **auto-advance** without requiring user interaction. A brief transition delay (0.5 seconds) is inserted between points to allow the user to shift their gaze to the next target position.

### Single Point Calibration Workflow

```
┌─────────────────────────────────────────────────┐
│ [First point only] User taps screen to begin    │
│ [Subsequent points] Auto-start after 0.5s delay │
└─────────────────────────┬───────────────────────┘
                          ↓
┌─────────────────────────────────────────────────┐
│ Display calibration point (green dot, 30pt)     │
│ Simultaneously:                                  │
│   - Record video (save to calibration.mp4)      │
│   - Real-time inference (Core ML + Vision)      │
└─────────────────────────┬───────────────────────┘
                          ↓
┌─────────────────────────────────────────────────┐
│ Duration: 2 seconds, collecting ~60 frames      │
│ Per frame:                                       │
│   - Face detection → crop face region           │
│   - MobileGaze inference → pitch, yaw           │
│   - Store values in array                       │
└─────────────────────────┬───────────────────────┘
                          ↓
┌─────────────────────────────────────────────────┐
│ Calculate averages:                              │
│   average_pitch = mean(pitch_samples)           │
│   average_yaw = mean(yaw_samples)               │
│ Store tuple: (avg_pitch, avg_yaw, target_x, y)  │
└─────────────────────────┬───────────────────────┘
                          ↓
┌─────────────────────────────────────────────────┐
│ Auto-advance to next point (0.5s delay)          │
│ No user tap required between points              │
└─────────────────────────────────────────────────┘
```

### User Interface Design

### User Interface Design

The calibration UI is designed to be **minimal and distraction-free** to ensure the user focuses entirely on the calibration target point. No headers, progress indicators, completed/pending point markers, or control buttons are shown during active calibration.

**Design Principles:**
- Only the **current calibration point** (green dot, 30pt) is displayed on screen
- A **countdown timer** (remaining seconds, e.g., "1.5s") is displayed at the **center of the calibration dot**, overlaid on top of the dot
- The countdown text uses a small, semi-transparent white font to avoid drawing attention away from the fixation target
- **No other UI elements** are shown: no title bar, no progress bar, no completed/pending point markers, no buttons
- Background is a solid dark/black color to maximize contrast with the green dot

```
┌─────────────────────────────┐
│                             │
│                             │
│                             │
│                             │
│            ●               │  ← Current calibration point (green dot)
│           1.5s             │  ← Countdown overlay at dot center
│                             │
│                             │
│                             │
│                             │
│                             │
│                             │
│                             │
│                             │
└─────────────────────────────┘

(No other UI elements visible during calibration)
```

### Data Structures

```swift
struct CalibrationPoint {
    let pointIndex: Int           // 0-11
    let targetX: Float            // Normalized coordinate 0-1
    let targetY: Float            // Normalized coordinate 0-1
    var pitchSamples: [Float]     // Collected pitch values
    var yawSamples: [Float]       // Collected yaw values
    var averagePitch: Float?      // Computed average pitch
    var averageYaw: Float?        // Computed average yaw
    var frameCount: Int           // Number of frames collected
    var timestamp: Date           // Collection timestamp
}

struct CalibrationSession {
    let sessionID: UUID
    let deviceModel: String
    let startTime: Date
    var points: [CalibrationPoint]
    var polynomialParams: PolynomialParams?
    var isValid: Bool
}
```

### Polynomial Fitting

After completing all 12 points, the application fits a second-degree polynomial mapping function:

**Input Data:**
```
[(pitch₁, yaw₁, x₁, y₁), (pitch₂, yaw₂, x₂, y₂), ..., (pitch₁₂, yaw₁₂, x₁₂, y₁₂)]
```

**Feature Expansion (degree=2):**
```
[1, pitch, yaw, pitch², pitch × yaw, yaw²]
```

**Ridge Regression Models:**
```
screen_x = w₀ + w₁·pitch + w₂·yaw + w₃·pitch² + w₄·pitch×yaw + w₅·yaw²
screen_y = v₀ + v₁·pitch + v₂·yaw + v₃·pitch² + v₄·pitch×yaw + v₅·yaw²
```

**Output:**
```swift
struct PolynomialParams: Codable {
    let weightsX: [Float]  // [w₀, w₁, w₂, w₃, w₄, w₅]
    let weightsY: [Float]  // [v₀, v₁, v₂, v₃, v₄, v₅]
}
```

### Swift Implementation for Polynomial Mapping

```swift
class PolynomialCalibrator {
    
    func fit(points: [CalibrationPoint]) -> PolynomialParams {
        // Build feature matrix X (12 × 6)
        // Build target vectors Y_x, Y_y (12 × 1)
        // Solve using Ridge regression
        // Return fitted parameters
    }
    
    func predict(pitch: Float, yaw: Float, params: PolynomialParams) -> (x: Float, y: Float) {
        // Feature expansion
        let features: [Float] = [
            1.0,
            pitch,
            yaw,
            pitch * pitch,
            pitch * yaw,
            yaw * yaw
        ]
        
        // Matrix multiplication
        let x = zip(features, params.weightsX).map(*).reduce(0, +)
        let y = zip(features, params.weightsY).map(*).reduce(0, +)
        
        // Clamp to valid range
        return (x: clamp(x, min: 0, max: 1), y: clamp(y, min: 0, max: 1))
    }
}
```

---

## Module 3: Validation

### Purpose

The Validation module serves as a critical quality checkpoint before proceeding to the experiment phase. It generates two video outputs and allows the user to visually assess calibration quality before deciding whether to proceed or recalibrate.

### Why Real-Time Inference is Required

The Validation module requires on-device model deployment for the following reasons:

1. **Prevent Wasted Effort**: If calibration is inaccurate, all subsequently recorded experiment data becomes unusable. Real-time validation allows us to detect calibration failures before the experiment begins.

2. **Immediate Feedback**: Users can review the validation log video to see whether their gaze predictions align with actual fixation targets. This builds confidence and allows immediate recalibration if needed.

3. **Resource Efficiency**: It is far more efficient to spend 30 seconds on validation than to discover after the experiment that the entire recording session is unusable.

This is why we deploy the Core ML model on the mobile device specifically for the Calibration and Validation stages, while the Experiment stage only records video for offline computer processing.

### Validation Point Positions

Validation points are randomly selected, avoiding overlap with calibration point positions:

| Point | X (Normalized) | Y (Normalized) |
|-------|----------------|----------------|
| V1 | 0.25 | 0.25 |
| V2 | 0.75 | 0.50 |
| V3 | 0.50 | 0.75 |
| V4 | 0.30 | 0.60 |
| V5 | 0.70 | 0.30 |

### Dual-Video Design

The Validation module produces **two separate video outputs**:

#### Video 1: User Validation Video (Clean UI)

This video is presented to the user during the validation phase. The interface is **minimal and distraction-free**, following the same design philosophy as the calibration screen:

- Only the **target point** (blue dot) is displayed on screen
- **No other UI elements**: no error text, no status indicators, no buttons
- Background is solid dark/black for maximum contrast
- This video serves as the source material for generating Video 2

```
┌─────────────────────────────┐
│                             │
│                             │
│                             │
│         ●                  │  ← Target point (blue dot only)
│                             │
│                             │
│                             │
│                             │
│                             │
│                             │
│                             │
│                             │
│                             │
│                             │
└─────────────────────────────┘

(No other UI elements visible during validation)
```

#### Video 2: Log / Diagnostic Video

This video is generated **after** validation data collection is complete, using Video 1 as the source. It overlays diagnostic information for review:

- Uses Video 1 as the base layer
- **Predicted gaze point** (red dot) is overlaid on each frame, showing where the model estimates the user is looking
- **Current Error** for the active validation point is displayed
- **Average Error** across all completed validation points is displayed
- Error metrics are shown in a small, semi-transparent overlay area (e.g., top or bottom corner) to avoid obscuring the target/gaze visualization

```
┌─────────────────────────────┐
│  ┌───────────────────────┐  │
│  │ Current Error: 3.2%   │  │  ← Semi-transparent overlay
│  │ Average Error: 2.8%   │  │
│  └───────────────────────┘  │
│                             │
│         ●                  │  ← Target point (blue)
│                             │
│              ○             │  ← Predicted gaze (red, mapped)
│                             │
│                             │
│                             │
│                             │
│                             │
│                             │
└─────────────────────────────┘
```

### Post-Validation User Decision

After validation data collection is complete, the application:

1. **Generates Log Video (Video 2)** with gaze overlay and error metrics
2. **Plays back the Log Video** to the user for review
3. **Presents a decision screen** with two options:

```
┌─────────────────────────────┐
│                             │
│   Validation Complete       │
│                             │
│   Average Error: 2.8%       │
│                             │
│   Would you like to         │
│   proceed to the experiment │
│   or recalibrate?           │
│                             │
│   ┌─────────────────────┐   │
│   │   Recalibrate       │   │  ← Returns to Module 2
│   └─────────────────────┘   │
│   ┌─────────────────────┐   │
│   │   Start Experiment  │   │  ← Proceeds to Module 4
│   └─────────────────────┘   │
│                             │
└─────────────────────────────┘
```

The user has full discretion to decide whether to proceed or recalibrate. No automatic pass/fail criteria are enforced, as the model is still in early development and may not consistently meet strict accuracy thresholds.

### Error Calculation

```swift
func calculateError(
    predicted: (x: Float, y: Float),
    target: (x: Float, y: Float)
) -> Float {
    let deltaX = predicted.x - target.x
    let deltaY = predicted.y - target.y
    let euclideanDistance = sqrt(deltaX * deltaX + deltaY * deltaY)
    
    // Normalize by diagonal length (√2 for unit square)
    let normalizedError = euclideanDistance / sqrt(2.0)
    
    return normalizedError * 100  // Return as percentage
}
```

---

## Module 4: Experiment

### Purpose

The Experiment module plays a user-provided stimulus video in full-screen mode while simultaneously recording the user's face through the front camera for later offline analysis.

### Workflow

The experiment follows a two-step process:

1. **Step 1 — Video Upload**: The user is prompted to select and upload a stimulus video file before the experiment begins
2. **Step 2 — Full-Screen Experiment**: Once the video is uploaded, the app immediately enters full-screen playback with simultaneous camera recording

```
┌─────────────────────────────────────────────────┐
│ Step 1: User selects a stimulus video file      │
│ (via Photo Library or Files App)                 │
└─────────────────────────┬───────────────────────┘
                          ↓
┌─────────────────────────────────────────────────┐
│ Step 2: Full-screen video playback begins       │
│ Camera recording starts simultaneously           │
│ No other UI elements visible                     │
└─────────────────────────┬───────────────────────┘
                          ↓
┌─────────────────────────────────────────────────┐
│ Video ends → Recording stops automatically       │
│ Output: experiment_recording.mp4 (face video)    │
└─────────────────────────────────────────────────┘
```

### Key Requirements

1. **Video Upload First**: The user must upload a stimulus video file before the experiment can begin
2. **Synchronized Start**: Video playback and camera recording must begin at exactly the same moment
3. **Full-Screen Playback**: The stimulus video plays in true full-screen mode with no visible UI chrome
4. **Locked Frame Rate**: Fixed at 30 frames per second
5. **No Real-Time Inference**: Recording only, minimizing performance overhead
6. **Maintain Calibration Validity**: User must maintain same posture as during calibration

### User Interface Design

#### Step 1: Video Upload Screen

```
┌─────────────────────────────┐
│                             │
│       Experiment Setup      │
│                             │
│   Please select a stimulus  │
│   video file to begin the   │
│   experiment.               │
│                             │
│   ┌─────────────────────┐   │
│   │   Choose Video File │   │  ← Opens file picker
│   └─────────────────────┘   │
│                             │
│   Selected: (none)          │
│                             │
│   ┌─────────────────────┐   │
│   │   Start Experiment  │   │  ← Disabled until video selected
│   └─────────────────────┘   │
│                             │
└─────────────────────────────┘
```

#### Step 2: Full-Screen Experiment (during playback)

```
┌─────────────────────────────┐
│                             │
│                             │
│                             │
│                             │
│    [Stimulus Video          │
│     Playing Full Screen]    │
│                             │
│                             │
│                             │
│                             │
│                             │
│                             │
│                             │
│                             │
└─────────────────────────────┘

(No UI elements visible — true full-screen playback)
```

### Video Import Options

The user selects a stimulus video file before the experiment begins:

| Method | Implementation | Use Case |
|--------|----------------|----------|
| Photo Library | PHPickerViewController | Videos already on device |
| Files App | UIDocumentPickerViewController | Videos from cloud storage or transferred files |

### Synchronization Mechanism

```swift
class ExperimentSession {
    
    let videoPlayer: AVPlayer
    let videoRecorder: VideoRecorder
    var metadata: SessionMetadata
    
    func startExperiment() {
        let startTime = CMTime.zero
        
        DispatchQueue.main.async {
            // Seek to beginning
            self.videoPlayer.seek(to: startTime)
            
            // Start recording
            self.videoRecorder.startRecording()
            
            // Start playback (full-screen, no UI chrome)
            self.videoPlayer.play()
            
            // Record start timestamp
            self.metadata.experimentStartTime = Date()
            self.metadata.experimentStartFrame = 0
        }
    }
    
    func endExperiment() {
        videoPlayer.pause()
        videoRecorder.stopRecording()
        metadata.experimentEndTime = Date()
    }
}
```

### Output

Upon experiment completion, the module generates the following output files:

| File | Description |
|------|-------------|
| experiment_recording.mp4 | Front camera recording of the user's face during the experiment |
| Frame timestamps | Per-frame timing data for synchronization with the stimulus video |

---

## Module 5: Export

### Purpose

The Export module packages all recorded data and metadata for transfer to a computer for offline analysis.

### Exported Files

| Filename | Type | Content | Estimated Size |
|----------|------|---------|----------------|
| calibration.mp4 | Video | Calibration recording | ~50 megabytes (24 seconds) |
| validation_user.mp4 | Video | Validation recording (clean UI, target points only) | ~20 megabytes (10 seconds) |
| validation_log.mp4 | Video | Validation recording with gaze overlay and error metrics | ~20 megabytes (10 seconds) |
| experiment_recording.mp4 | Video | Front camera recording during experiment | ~200 megabytes (2 minutes) |
| calibration_params.json | JSON | Polynomial parameters | < 1 kilobyte |
| session_metadata.json | JSON | Complete metadata | ~10 kilobytes |

### calibration_params.json

This file contains only the polynomial mapping function parameters:

```json
{
    "weights_x": [0.5, -0.12, 0.08, 0.02, -0.01, 0.03],
    "weights_y": [0.5, 0.15, -0.05, 0.01, 0.02, -0.02]
}
```

These 12 parameters (6 for X, 6 for Y) are loaded by the computer-side analysis pipeline to convert pitch/yaw angles to screen coordinates.

### session_metadata.json

This file contains comprehensive session information organized into six categories:

#### Category 1: Session Information
Records basic identification and traceability data:
- Unique session identifier (UUID)
- Subject/participant identifier
- Device model (e.g., "iPhone 16 Pro")
- iOS version
- Application version
- Session creation timestamp

#### Category 2: Recording Settings
Records technical parameters to ensure data quality:
- Video resolution (e.g., "1920x1080")
- Video codec (e.g., "HEVC" or "H.264")
- Requested frame rate
- Actual achieved frame rate
- Color space information

#### Category 3: Calibration Details
Records complete calibration data for verification and troubleshooting:
- Number of calibration points (12)
- Duration per point in milliseconds
- For each point:
  - Target coordinates (normalized)
  - Average pitch and yaw values
  - Number of samples collected
  - Start and end frame indices

#### Category 4: Validation Results
Records validation outcome for reference:
- Number of validation points
- Per-point: target coordinates, predicted coordinates, error percentage
- Average error across all points
- Maximum single-point error
- User decision: "proceed" or "recalibrate"

#### Category 5: Experiment Information
Records experiment session details:
- Experiment video filename
- Video duration in milliseconds
- Recording duration in milliseconds
- Total frames recorded
- Frames with successful face detection
- Face detection success rate
- Start and end timestamps

#### Category 6: Frame Timestamps
Records precise timing for every frame to enable accurate alignment:
- Calibration video: frame index → timestamp (milliseconds)
- Experiment video: frame index → timestamp (milliseconds)

This frame-level timing data is critical for synchronizing gaze predictions with stimulus video content.

#### Optional Additional Fields

For enhanced analysis, consider adding:

| Field | Purpose |
|-------|---------|
| Ambient light level | Assess environmental conditions affecting detection quality |
| Device orientation (gyroscope) | Detect if user moved the phone during experiment |
| Per-frame face detection confidence | Filter low-quality frames during analysis |
| Per-frame face bounding box | Track head movement patterns |

#### Complete JSON Example

```json
{
    "session_info": {
        "session_id": "a1b2c3d4-e5f6-7890-abcd-ef1234567890",
        "subject_id": "S001",
        "created_at": "2024-04-13T10:30:00Z",
        "device_model": "iPhone 16 Pro",
        "ios_version": "18.0",
        "app_version": "1.0.0"
    },
    
    "recording_settings": {
        "resolution": "1920x1080",
        "codec": "HEVC",
        "requested_fps": 30,
        "actual_fps": 29.97,
        "color_space": "BT.709"
    },
    
    "calibration": {
        "points_count": 12,
        "duration_per_point_ms": 2000,
        "total_duration_ms": 24000,
        "successful_points": 12,
        "failed_points": 0,
        "points": [
            {
                "index": 0,
                "target_x": 0.10,
                "target_y": 0.10,
                "average_pitch": -0.15,
                "average_yaw": -0.22,
                "sample_count": 58,
                "start_frame": 0,
                "end_frame": 57
            },
            {
                "index": 1,
                "target_x": 0.50,
                "target_y": 0.10,
                "average_pitch": -0.14,
                "average_yaw": 0.01,
                "sample_count": 60,
                "start_frame": 58,
                "end_frame": 117
            }
        ],
        "polynomial_params": {
            "weights_x": [0.5, -0.12, 0.08, 0.02, -0.01, 0.03],
            "weights_y": [0.5, 0.15, -0.05, 0.01, 0.02, -0.02]
        }
    },
    
    "validation": {
        "points_count": 5,
        "average_error_percent": 2.8,
        "max_error_percent": 4.5,
        "user_decision": "proceed",
        "points": [
            {
                "target_x": 0.25,
                "target_y": 0.25,
                "predicted_x": 0.27,
                "predicted_y": 0.23,
                "error_percent": 2.8
            },
            {
                "target_x": 0.75,
                "target_y": 0.50,
                "predicted_x": 0.73,
                "predicted_y": 0.52,
                "error_percent": 2.8
            }
        ]
    },
    
    "experiment": {
        "video_name": "tiktok_body_stimulus_01.mp4",
        "video_duration_ms": 120000,
        "recording_duration_ms": 120150,
        "total_frames": 3604,
        "frames_with_face": 3580,
        "face_detection_rate": 0.993,
        "start_time": "2024-04-13T10:32:00Z",
        "end_time": "2024-04-13T10:34:00Z"
    },
    
    "frame_timestamps": {
        "calibration": [
            {"frame": 0, "timestamp_ms": 0.0},
            {"frame": 1, "timestamp_ms": 33.3},
            {"frame": 2, "timestamp_ms": 66.7}
        ],
        "experiment": [
            {"frame": 0, "timestamp_ms": 0.0},
            {"frame": 1, "timestamp_ms": 33.3},
            {"frame": 2, "timestamp_ms": 66.7}
        ]
    }
}
```

### Export Methods

| Method | Use Case | Implementation |
|--------|----------|----------------|
| Share Sheet | Single file export | UIActivityViewController |
| Files App | Batch export | FileManager with document directory |
| AirDrop | Quick transfer to Mac | UIActivityViewController |
| ZIP Archive | All files packaged | ZIPFoundation library (optional) |

---

## Technical Stack

### Framework Dependencies

| Functionality | Framework | Description |
|---------------|-----------|-------------|
| User Interface | SwiftUI | Modern declarative UI framework |
| Camera | AVFoundation | Video capture and recording |
| Face Detection | Vision | Apple's native face detection |
| Gaze Inference | Core ML | MobileGaze model execution |
| Video Playback | AVKit | Experiment video playback |
| File Operations | FileManager | Video storage and export |
| Data Serialization | Codable | JSON encoding/decoding |

### Third-Party Libraries

| Library | Purpose | Required |
|---------|---------|----------|
| ZIPFoundation | File archiving | Optional |

---

## Model Conversion

### Conversion Pipeline

```
PyTorch (.pt) → ONNX (.onnx) → Core ML (.mlpackage)
```

### Step 1: PyTorch to ONNX

```python
import torch
import torch.onnx

# Load model
model = load_mobilenetv2_gaze()
model.load_state_dict(torch.load("mobilenetv2.pt"))
model.eval()

# Export to ONNX
dummy_input = torch.randn(1, 3, 448, 448)
torch.onnx.export(
    model,
    dummy_input,
    "mobilegaze.onnx",
    input_names=["input"],
    output_names=["pitch_logits", "yaw_logits"],
    dynamic_axes={"input": {0: "batch_size"}},
    opset_version=12
)
```

### Step 2: ONNX to Core ML

```python
import coremltools as ct

# Convert
mlmodel = ct.converters.onnx.convert(
    model="mobilegaze.onnx",
    minimum_ios_deployment_target="15.0"
)

# Add metadata
mlmodel.author = "Gaze Tracking Research Team"
mlmodel.short_description = "MobileGaze model for gaze direction estimation"
mlmodel.input_description["input"] = "448x448 RGB face image"
mlmodel.output_description["pitch_logits"] = "Pitch angle class logits"
mlmodel.output_description["yaw_logits"] = "Yaw angle class logits"

# Save
mlmodel.save("MobileGaze.mlpackage")
```

### Core ML Model Specifications

| Property | Name | Shape | Data Type |
|----------|------|-------|-----------|
| Input | input | (1, 3, 448, 448) | Float32 |
| Output | pitch_logits | (1, 90) | Float32 |
| Output | yaw_logits | (1, 90) | Float32 |

### Post-Processing (Softmax + Weighted Sum)

```swift
class GazeEstimator {
    
    let model: MobileGaze
    let config: GazeConfig  // angleMin, angleMax, numBins
    
    func predict(faceImage: CVPixelBuffer) -> (pitch: Float, yaw: Float)? {
        // Run inference
        guard let output = try? model.prediction(input: faceImage) else {
            return nil
        }
        
        // Apply softmax
        let pitchProbabilities = softmax(output.pitch_logits)
        let yawProbabilities = softmax(output.yaw_logits)
        
        // Weighted sum to get expected bin index
        let pitchIndex = weightedSum(probabilities: pitchProbabilities)
        let yawIndex = weightedSum(probabilities: yawProbabilities)
        
        // Convert to angles (radians)
        let binSize = (config.angleMax - config.angleMin) / Float(config.numBins)
        let pitch = (pitchIndex * binSize + config.angleMin) * .pi / 180.0
        let yaw = (yawIndex * binSize + config.angleMin) * .pi / 180.0
        
        return (pitch, yaw)
    }
}
```

---

## Development Plan

### Milestone Overview

| Phase | Task | Duration | Deliverable |
|-------|------|----------|-------------|
| M1 | Model Conversion | 2 days | MobileGaze.mlpackage |
| M2 | Project Foundation | 3 days | Project structure, navigation, camera |
| M3 | Preview Module | 2 days | Face detection, status checks |
| M4 | Calibration Module | 4 days | 12-point calibration (minimal UI, auto-advance), polynomial fitting |
| M5 | Validation Module | 3 days | Dual-video validation, log video with gaze overlay, user decision flow |
| M6 | Experiment Module | 3 days | Video upload, full-screen playback, synchronized recording |
| M7 | Export Module | 2 days | File packaging, sharing |
| M8 | Testing & Polish | 3 days | Bug fixes, performance optimization |

**Total Estimated Duration: Approximately 3.5 weeks**

### Detailed Task Breakdown

#### M1: Model Conversion (2 days)

- [ ] Set up coremltools environment
- [ ] Export PyTorch model to ONNX format
- [ ] Convert ONNX to Core ML
- [ ] Write Swift inference wrapper
- [ ] Validate inference accuracy (compare with Python results)

#### M2: Project Foundation (3 days)

- [ ] Create Xcode project (SwiftUI)
- [ ] Design application architecture (MVVM pattern)
- [ ] Implement navigation flow
- [ ] Create AVFoundation camera wrapper
- [ ] Create video recording service
- [ ] Configure Info.plist permissions

#### M3: Preview Module (2 days)

- [ ] Camera preview user interface
- [ ] Integrate Vision framework face detection
- [ ] Implement status check logic
- [ ] Create status feedback user interface

#### M4: Calibration Module (4 days)

- [ ] Calculate 12-point layout coordinates
- [ ] Create minimal calibration point UI (dot + countdown overlay only)
- [ ] Implement tap-to-start for first point, auto-advance for subsequent points
- [ ] Implement record-while-inferring logic
- [ ] Build data collection and storage system
- [ ] Implement polynomial fitting algorithm
- [ ] Add video saving functionality

#### M5: Validation Module (3 days)

- [ ] Generate random validation points
- [ ] Create minimal validation UI (target point only, no overlays)
- [ ] Implement real-time prediction and data collection
- [ ] Create error calculation logic
- [ ] Generate log video with gaze overlay and error metrics
- [ ] Build log video playback screen
- [ ] Implement user decision screen (proceed / recalibrate)

#### M6: Experiment Module (3 days)

- [ ] Build video upload/selection screen
- [ ] Implement full-screen video playback (no UI chrome)
- [ ] Implement synchronized start mechanism (playback + camera recording)
- [ ] Build auto-stop on video end with recording output generation

#### M7: Export Module (2 days)

- [ ] Generate metadata JSON files
- [ ] Implement file packaging
- [ ] Add sharing functionality
- [ ] Create export confirmation user interface

#### M8: Testing & Polish (3 days)

- [ ] Conduct device testing
- [ ] Performance profiling
- [ ] Memory optimization
- [ ] Handle edge cases
- [ ] User interface refinement

---

## Risk Assessment

### Technical Risks

| Risk | Impact | Mitigation Strategy |
|------|--------|---------------------|
| Core ML accuracy loss | Reduced gaze accuracy | Compare outputs with Python implementation post-conversion |
| Real-time inference performance | Frame drops | Use GPU inference, consider reducing input resolution |
| Unstable frame rate | Timestamp misalignment | Lock frame rate, record actual timestamps per frame |
| Memory overflow | Application crash | Release video frames promptly, limit buffer sizes |

### User Experience Considerations

| Issue | Solution |
|-------|----------|
| Calibration fatigue | Auto-advance between points, minimal UI to reduce cognitive load |
| Unclear fixation targets | Clean screen with only the target dot and countdown timer visible |
| Validation uncertainty | Play back log video with gaze overlay so user can visually assess quality |
| Mid-experiment exit desire | Confirmation dialog, option to save partial recording |

### Privacy Compliance

| Requirement | Implementation |
|-------------|----------------|
| Camera Permission | Add usage description in Info.plist |
| Privacy Policy | Inform users about data usage |
| Data Storage | Local storage only, user controls export |
| Research Ethics | Obtain IRB approval for formal research studies |

---

## Project File Structure

```
GazeTrackingApp/
├── GazeTrackingApp.xcodeproj
├── GazeTrackingApp/
│   ├── App/
│   │   ├── GazeTrackingApp.swift           # Application entry point
│   │   └── ContentView.swift               # Main navigation
│   │
│   ├── Models/
│   │   ├── MobileGaze.mlpackage            # Core ML model
│   │   ├── CalibrationPoint.swift          # Calibration point data
│   │   ├── CalibrationSession.swift        # Session data
│   │   ├── PolynomialParams.swift          # Mapping parameters
│   │   └── SessionMetadata.swift           # Metadata structure
│   │
│   ├── Services/
│   │   ├── CameraService.swift             # Camera management
│   │   ├── VideoRecorder.swift             # Video recording
│   │   ├── FaceDetector.swift              # Face detection
│   │   ├── GazeEstimator.swift             # Gaze inference
│   │   ├── PolynomialCalibrator.swift      # Polynomial fitting
│   │   ├── ValidationVideoGenerator.swift  # Generate log video with gaze overlay
│   │   └── ExportService.swift             # File export
│   │
│   ├── Views/
│   │   ├── Preview/
│   │   │   ├── PreviewView.swift
│   │   │   └── PreviewViewModel.swift
│   │   │
│   │   ├── Calibration/
│   │   │   ├── CalibrationView.swift       # Minimal UI: dot + countdown only
│   │   │   ├── CalibrationPointView.swift
│   │   │   └── CalibrationViewModel.swift
│   │   │
│   │   ├── Validation/
│   │   │   ├── ValidationView.swift        # Clean UI: target point only
│   │   │   ├── ValidationLogPlayerView.swift  # Log video playback
│   │   │   ├── ValidationDecisionView.swift   # Proceed / Recalibrate choice
│   │   │   └── ValidationViewModel.swift
│   │   │
│   │   ├── Experiment/
│   │   │   ├── VideoUploadView.swift       # Video file selection screen
│   │   │   ├── ExperimentView.swift        # Full-screen playback + recording
│   │   │   └── ExperimentViewModel.swift
│   │   │
│   │   └── Export/
│   │       ├── ExportView.swift
│   │       └── ExportViewModel.swift
│   │
│   ├── Utils/
│   │   ├── Constants.swift                 # Constant definitions
│   │   ├── Extensions.swift                # Extension methods
│   │   └── Logger.swift                    # Logging utilities
│   │
│   ├── Resources/
│   │   └── Assets.xcassets                 # Image assets
│   │
│   └── Info.plist
│
└── README.md
```

---

## Appendix

### A. iPhone 16 Pro Camera Specifications

| Parameter | Value |
|-----------|-------|
| Front Camera | 12 Megapixels TrueDepth |
| Maximum Video | 4K resolution at 60 frames per second |
| Slow Motion | 1080p resolution at 120 frames per second |
| Recommended | 1080p resolution at 30 frames per second |

### B. Reference Documentation

- [Apple Vision Framework Documentation](https://developer.apple.com/documentation/vision)
- [Core ML Documentation](https://developer.apple.com/documentation/coreml)
- [AVFoundation Documentation](https://developer.apple.com/documentation/avfoundation)
- [coremltools Documentation](https://coremltools.readme.io/)

### C. Glossary

| Term | Definition |
|------|------------|
| Pitch | Vertical gaze angle (looking up or down) |
| Yaw | Horizontal gaze angle (looking left or right) |
| AOI | Area of Interest - defined screen regions for analysis |
| PoG | Point of Gaze - estimated screen fixation location |
| Polynomial Mapping | Mathematical function converting gaze angles to screen coordinates |
| Ridge Regression | Regression method with L2 regularization to prevent overfitting |
