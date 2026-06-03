import CoreGraphics
import Foundation
import Vision

struct RecognizedTextObservation {
    let text: String
    let boundingBox: CGRect
}

struct ScreenOCRResult {
    let text: String
    let observations: [RecognizedTextObservation]
    let imageSize: CGSize
}

final class ScreenTextRecognizer {
    func recognizeText(in image: CGImage) throws -> String {
        try recognize(in: image).text
    }

    func recognize(in image: CGImage) throws -> ScreenOCRResult {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false

        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        try handler.perform([request])

        let observations = (request.results ?? []).compactMap { observation -> RecognizedTextObservation? in
            guard let text = observation.topCandidates(1).first?.string.trimmingCharacters(in: .whitespacesAndNewlines),
                  text.isEmpty == false
            else {
                return nil
            }

            return RecognizedTextObservation(text: text, boundingBox: observation.boundingBox)
        }.sorted { left, right in
            let leftBox = left.boundingBox
            let rightBox = right.boundingBox
            if abs(leftBox.midY - rightBox.midY) > 0.01 {
                return leftBox.midY > rightBox.midY
            }
            return leftBox.minX < rightBox.minX
        }

        return ScreenOCRResult(
            text: observations.map(\.text).joined(separator: "\n"),
            observations: observations,
            imageSize: CGSize(width: image.width, height: image.height)
        )
    }
}
