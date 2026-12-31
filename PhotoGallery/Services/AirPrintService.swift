import UIKit

@MainActor
final class AirPrintService {
    static let shared = AirPrintService()

    /// Opens Apple's native printer picker so you can select your Canon SELPHY CP1500 once and remember it.
    func pickPrinter(
        currentlySelectedURL: String?,
        completion: @escaping (URL?, String?) -> Void
    ) {
        let initialPrinter: UIPrinter? = currentlySelectedURL
            .flatMap { URL(string: $0) }
            .map { UIPrinter(url: $0) }

        let picker = UIPrinterPickerController(initiallySelectedPrinter: initialPrinter)
        picker.present(animated: true) { controller, userDidSelect, _ in
            if userDidSelect, let printer = controller.selectedPrinter {
                completion(printer.url, printer.displayName)
            } else {
                completion(nil, nil)
            }
        }
    }

    /// Prints a photo via AirPrint to the Canon SELPHY CP1500.
    /// If `directPrinterURL` is provided, sends straight to that printer with 1 tap.
    /// Otherwise presents the standard iOS AirPrint sheet.
    func printPhoto(
        _ image: UIImage,
        jobName: String = "Foto Evento",
        directPrinterURL: String? = nil,
        completion: ((Bool, Error?) -> Void)? = nil
    ) {
        guard UIPrintInteractionController.isPrintingAvailable else {
            let err = NSError(
                domain: "AirPrintService",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: "AirPrint no está disponible en este dispositivo."]
            )
            completion?(false, err)
            return
        }

        let printController = UIPrintInteractionController.shared
        let printInfo = UIPrintInfo(dictionary: nil)
        printInfo.outputType = .photo
        printInfo.jobName = jobName
        printInfo.duplex = .none
        printInfo.orientation = image.size.width >= image.size.height ? .landscape : .portrait

        printController.printInfo = printInfo
        printController.printingItem = image

        if let urlString = directPrinterURL, let printerURL = URL(string: urlString) {
            let printer = UIPrinter(url: printerURL)
            printer.contactPrinter { available in
                Task { @MainActor in
                    if available {
                        printController.print(to: printer) { _, completed, error in
                            completion?(completed, error)
                        }
                    } else {
                        // Fallback to standard sheet if the saved printer isn't reachable yet
                        printController.present(animated: true) { _, completed, error in
                            completion?(completed, error)
                        }
                    }
                }
            }
        } else {
            printController.present(animated: true) { _, completed, error in
                completion?(completed, error)
            }
        }
    }
}
