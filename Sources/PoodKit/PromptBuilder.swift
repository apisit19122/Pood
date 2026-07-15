public enum PromptBuilder {
    public static func build(basePrompt: String, dictionaryWords: [String]) -> String {
        guard !dictionaryWords.isEmpty else { return basePrompt }
        let joined = dictionaryWords.joined(separator: ", ")
        return basePrompt
            + "\n\nคำศัพท์เฉพาะที่อาจปรากฏในเสียง — ถ้าได้ยินคำเหล่านี้ให้สะกดตามนี้เป๊ะ ๆ: "
            + joined
    }
}
