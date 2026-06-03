import Foundation

struct AgentResult {
    let text: String
    let provider: AgentProvider
    let capturedScreen: CapturedScreen?
}

enum AgentProvider: Equatable {
    case localFallback
    case openAI(model: String)
}

struct CapturedScreen {
    let width: Int
    let height: Int
    let pngData: Data

    var sizeLabel: String {
        "\(width)x\(height)"
    }
}
