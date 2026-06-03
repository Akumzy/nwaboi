import Foundation

struct CaptureStatus: Equatable {
    enum State: Equatable {
        case idle
        case capturing
        case failed(String)
    }

    enum IntelligenceMode: Equatable {
        case localFallback
        case openAI(model: String)
    }

    var state: State = .idle
    var lastCapturedAt: Date?
    var lastCaptureSize: String?
    var captureCount = 0
    var intelligenceMode: IntelligenceMode = .localFallback

    var stateLabel: String {
        switch state {
        case .idle:
            return lastCapturedAt == nil ? "Not watching" : "Idle"
        case .capturing:
            return "Reading now"
        case .failed:
            return "Read failed"
        }
    }

    var modeLabel: String {
        switch intelligenceMode {
        case .localFallback:
            return "AI: local fallback"
        case .openAI(let model):
            return "AI: \(model)"
        }
    }
}
