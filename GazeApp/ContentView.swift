import SwiftUI

enum AppPhase {
    case preview
    case calibration
    case validation(CalibrationSession)
    case experiment(CalibrationSession)
    case export(CalibrationSession)
}

struct ContentView: View {
    @State private var phase: AppPhase = .preview

    var body: some View {
        switch phase {
        case .preview:
            PreviewView {
                phase = .calibration
            }

        case .calibration:
            CalibrationView { session in
                phase = .validation(session)
            }

        case .validation(let session):
            ValidationView(
                session: session,
                onProceed:     { phase = .experiment(session) },
                onRecalibrate: { phase = .calibration }
            )

        case .experiment(let session):
            ExperimentView(session: session) {
                phase = .export(session)
            }

        case .export(let session):
            ExportView(session: session) {
                phase = .preview
            }
        }
    }
}
