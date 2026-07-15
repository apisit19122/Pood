import Foundation

public final class DictionaryStore {
    public static var defaultFileURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("pood")
            .appendingPathComponent("dictionary.txt")
    }

    private let fileURL: URL

    public init(fileURL: URL = DictionaryStore.defaultFileURL) {
        self.fileURL = fileURL
    }

    public func loadWords() -> [String] {
        guard let content = try? String(contentsOf: fileURL, encoding: .utf8) else {
            return []
        }
        return content
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("#") }
    }

    public func save(words: [String]) {
        let dir = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let content = words.joined(separator: "\n") + "\n"
        do {
            try content.write(to: fileURL, atomically: true, encoding: .utf8)
        } catch {
            print("บันทึก dictionary ไม่สำเร็จ: \(error.localizedDescription)")
        }
    }
}
