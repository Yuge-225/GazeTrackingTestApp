import SwiftUI

struct CalibrationView: View {
    let onComplete: (CalibrationSession) -> Void

    @StateObject private var viewModel = CalibrationViewModel()

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black.ignoresSafeArea()

                // Progress label
                VStack {
                    Text("Calibration  \(viewModel.currentPointIndex + 1) / \(CalibrationConfig.pointCount)")
                        .foregroundColor(.white.opacity(0.7))
                        .font(.headline)
                        .padding(.top, 24)
                    Spacer()
                }

                // Calibration dot — auto-advances every 10 s
                if viewModel.currentPointIndex < CalibrationConfig.pointCount {
                    let pos = CalibrationConfig.points[viewModel.currentPointIndex]
                    CalibrationDotView(
                        fixationLetter: viewModel.fixationLetter,
                        countdown:      viewModel.countdown,
                        duration:       CalibrationConfig.pointDuration,
                        isCollecting:   viewModel.isCollecting
                    )
                    .position(x: pos.x * geo.size.width,
                              y: pos.y * geo.size.height)
                    .animation(.easeInOut(duration: 0.25), value: viewModel.currentPointIndex)
                }
            }
        }
        .onAppear  { viewModel.start() }
        .onDisappear { viewModel.stop() }
        .onChange(of: viewModel.isComplete) { _, complete in
            if complete, let session = viewModel.session {
                onComplete(session)
            }
        }
    }
}

// MARK: - Dot view

private struct CalibrationDotView: View {
    let fixationLetter: String
    let countdown: Double
    let duration: Double
    let isCollecting: Bool

    @State private var pulse = false

    private var collectionProgress: Double { 1.0 - countdown / duration }
    private let ringSize: CGFloat = (CalibrationConfig.dotRadius + 12) * 2
    private let lineWidth: CGFloat = 4

    var body: some View {
        ZStack {
            // Background ring
            Circle()
                .stroke(Color.white.opacity(0.2), lineWidth: lineWidth)
                .frame(width: ringSize, height: ringSize)

            // Collection progress ring — fills green as time elapses
            if isCollecting {
                Circle()
                    .trim(from: 0, to: collectionProgress)
                    .stroke(Color.green,
                            style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .frame(width: ringSize, height: ringSize)
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.05), value: collectionProgress)
            }

            // Completed ring — stays full green briefly after recording
            if !isCollecting {
                Circle()
                    .trim(from: 0, to: 1.0)
                    .stroke(Color.green.opacity(0.5),
                            style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .frame(width: ringSize, height: ringSize)
            }

            // Center dot
            Circle()
                .fill(isCollecting ? Color.white : Color.green.opacity(0.7))
                .frame(width: CalibrationConfig.dotRadius * 2,
                       height: CalibrationConfig.dotRadius * 2)
                .scaleEffect(pulse ? 1.2 : 1.0)

            // Fixation letter — always visible so the user can lock fovea on it
            Text(fixationLetter)
                .font(.system(size: 15, weight: .bold, design: .monospaced))
                .foregroundColor(.black)
                .id(fixationLetter)
        }
        .onChange(of: isCollecting) { _, collecting in
            if collecting {
                withAnimation(.easeInOut(duration: 0.5).repeatForever(autoreverses: true)) {
                    pulse = true
                }
            } else {
                var t = Transaction(); t.disablesAnimations = true
                withTransaction(t) { pulse = false }
            }
        }
    }
}
