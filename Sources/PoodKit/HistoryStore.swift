import Foundation

public struct HistoryEntry: Identifiable, Equatable {
    public let id: UUID
    public let text: String
    public let timestamp: Date
    public let audioDuration: TimeInterval
    public let model: String
    public let latency: TimeInterval

    public init(id: UUID, text: String, timestamp: Date,
                audioDuration: TimeInterval, model: String, latency: TimeInterval) {
        self.id = id
        self.text = text
        self.timestamp = timestamp
        self.audioDuration = audioDuration
        self.model = model
        self.latency = latency
    }
}

public final class HistoryStore: ObservableObject {
    public static let capacity = 50

    @Published public private(set) var entries: [HistoryEntry] = []

    public init() {}

    public func add(_ entry: HistoryEntry) {
        entries.insert(entry, at: 0)
        if entries.count > Self.capacity {
            entries.removeLast(entries.count - Self.capacity)
        }
    }
}
