import Foundation

struct ChatSession: Identifiable, Codable, Equatable {
    let id: UUID
    var title: String
    let createdAt: Date
    var updatedAt: Date
    var messages: [ChatMessage]

    init(
        id: UUID = UUID(),
        title: String,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        messages: [ChatMessage]
    ) {
        self.id = id
        self.title = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "New chat" : title
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.messages = messages
    }

    var menuTitle: String {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return title.isEmpty ? "New chat" : title
    }

    var preview: String {
        messages
            .last(where: { $0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false })?
            .text
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            ?? "No messages yet"
    }
}
