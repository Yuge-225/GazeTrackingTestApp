import Foundation
import UIKit

class ExportService {

    // Packages all session files and presents a share sheet.
    // TODO: implement in M7
    func export(sessionDirectory: URL, from viewController: UIViewController) {
        let items: [Any] = [sessionDirectory]
        let ac = UIActivityViewController(activityItems: items, applicationActivities: nil)
        viewController.present(ac, animated: true)
    }

    // Saves calibration_params.json to the given directory.
    func saveCalibrationParams(_ params: PolynomialParams, to directory: URL) throws {
        let data = try JSONEncoder().encode(params)
        let url  = directory.appendingPathComponent("calibration_params.json")
        try data.write(to: url)
    }
}
