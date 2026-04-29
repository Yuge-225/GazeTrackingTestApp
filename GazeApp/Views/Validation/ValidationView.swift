import SwiftUI

struct ValidationView: View {
    let session: CalibrationSession
    let onProceed: () -> Void
    let onRecalibrate: () -> Void

    @StateObject private var viewModel: ValidationViewModel

    init(session: CalibrationSession,
         onProceed: @escaping () -> Void,
         onRecalibrate: @escaping () -> Void) {
        self.session       = session
        self.onProceed     = onProceed
        self.onRecalibrate = onRecalibrate
        _viewModel = StateObject(wrappedValue: ValidationViewModel(session: session))
    }

    var body: some View {
        Group {
            if viewModel.isComplete {
                ValidationDoneView(onProceed: onProceed, onRecalibrate: onRecalibrate)
            } else {
                ValidationCollectionView(viewModel: viewModel)
            }
        }
        .onAppear   { viewModel.start() }
        .onDisappear { viewModel.stop() }
    }
}

// MARK: - Collection phase

private struct ValidationCollectionView: View {
    @ObservedObject var viewModel: ValidationViewModel

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black.ignoresSafeArea()

                VStack {
                    Text("Validation  \(viewModel.currentPointIndex + 1) / \(ValidationConfig.pointCount)")
                        .foregroundColor(.white.opacity(0.7))
                        .font(.headline)
                        .padding(.top, 24)
                    Spacer()
                }

                if viewModel.currentPointIndex < ValidationConfig.pointCount {
                    let pos = ValidationConfig.points[viewModel.currentPointIndex]
                    ValidationDotView(
                        fixationLetter: viewModel.fixationLetter,
                        countdown:      viewModel.countdown,
                        duration:       ValidationConfig.pointDuration,
                        isCollecting:   viewModel.isCollecting
                    )
                    .position(x: pos.x * geo.size.width,
                              y: pos.y * geo.size.height)
                    .animation(.easeInOut(duration: 0.25), value: viewModel.currentPointIndex)
                }
            }
        }
    }
}

// MARK: - Dot view

private struct ValidationDotView: View {
    let fixationLetter: String
    let countdown: Double
    let duration: Double
    let isCollecting: Bool

    @State private var pulse = false

    private var collectionProgress: Double { 1.0 - countdown / duration }
    private let ringSize: CGFloat = (ValidationConfig.dotRadius + 12) * 2
    private let lineWidth: CGFloat = 4

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.2), lineWidth: lineWidth)
                .frame(width: ringSize, height: ringSize)

            if isCollecting {
                Circle()
                    .trim(from: 0, to: collectionProgress)
                    .stroke(Color.yellow,
                            style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .frame(width: ringSize, height: ringSize)
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.05), value: collectionProgress)
            }

            if !isCollecting {
                Circle()
                    .trim(from: 0, to: 1.0)
                    .stroke(Color.yellow.opacity(0.5),
                            style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .frame(width: ringSize, height: ringSize)
            }

            Circle()
                .fill(isCollecting ? Color.white : Color.yellow.opacity(0.7))
                .frame(width: ValidationConfig.dotRadius * 2,
                       height: ValidationConfig.dotRadius * 2)
                .scaleEffect(pulse ? 1.2 : 1.0)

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

// MARK: - Done screen

private struct ValidationDoneView: View {
    let onProceed: () -> Void
    let onRecalibrate: () -> Void

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 32) {
                Spacer()

                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 64))
                    .foregroundColor(.green)

                VStack(spacing: 8) {
                    Text("Validation Recorded")
                        .font(.title2.bold())
                        .foregroundColor(.white)
                    Text("Accuracy will be computed on the PC\nafter offline processing.")
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.5))
                        .multilineTextAlignment(.center)
                }

                Spacer()

                VStack(spacing: 14) {
                    Button(action: onProceed) {
                        Text("Proceed to Experiment")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.green)
                            .foregroundColor(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                    }

                    Button(action: onRecalibrate) {
                        Text("Recalibrate")
                            .font(.subheadline)
                            .foregroundColor(.white.opacity(0.6))
                    }
                }
                .padding(.horizontal, 32)
                .padding(.bottom, 48)
            }
        }
    }
}
