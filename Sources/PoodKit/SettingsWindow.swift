import AppKit
import SwiftUI

@MainActor
public final class SettingsWindowController: NSWindowController {
    public init(
        settings: SettingsStore,
        dictionary: DictionaryStore,
        history: HistoryStore,
        onSettingsChanged: @escaping () -> Void
    ) {
        let view = SettingsRootView(
            model: SettingsViewModel(settings: settings, dictionary: dictionary),
            history: history,
            onSettingsChanged: onSettingsChanged
        )
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 420),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "Pood Settings"
        window.isReleasedWhenClosed = false
        window.level = .floating
        window.contentView = NSHostingView(rootView: view)
        super.init(window: window)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    public func show() {
        NSApp.activate(ignoringOtherApps: true)
        window?.center()
        window?.makeKeyAndOrderFront(nil)
    }
}

@MainActor
final class SettingsViewModel: ObservableObject {
    let settings: SettingsStore
    let dictionary: DictionaryStore

    @Published var apiKey: String
    @Published var model: String
    @Published var customModel: String = ""
    @Published var hotkey: HotkeyKey
    @Published var maxRecordingSeconds: Double
    @Published var systemPrompt: String
    @Published var words: [String]
    @Published var newWord: String = ""
    @Published var keyTestResult: String?

    init(settings: SettingsStore, dictionary: DictionaryStore) {
        self.settings = settings
        self.dictionary = dictionary
        apiKey = settings.apiKey ?? ""
        model = settings.model
        hotkey = settings.hotkey
        maxRecordingSeconds = Double(settings.maxRecordingSeconds)
        systemPrompt = settings.systemPrompt
        words = dictionary.loadWords()
        let known = [SettingsStore.defaultModel, SettingsStore.alternateModel]
        if !known.contains(settings.model) {
            customModel = settings.model
            model = "custom"
        }
    }

    var resolvedModel: String {
        if model == "custom" {
            let trimmed = customModel.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                return SettingsStore.defaultModel
            }
            return trimmed
        }
        return model
    }

    func save() {
        settings.apiKey = apiKey.isEmpty ? nil : apiKey
        settings.model = resolvedModel
        settings.hotkey = hotkey
        settings.maxRecordingSeconds = Int(maxRecordingSeconds)
        settings.systemPrompt = systemPrompt
        dictionary.save(words: words)
    }

    func testKey() {
        keyTestResult = "กำลังทดสอบ…"
        let key = apiKey
        Task { [weak self] in
            guard let self else { return }
            let client = OpenRouterClient(settings: self.settings)
            let ok = await client.validateKey(key)
            self.keyTestResult = ok ? "✓ ใช้งานได้" : "✗ key ไม่ถูกต้องหรือต่อไม่ได้"
        }
    }

    func addWord() {
        let trimmed = newWord.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        words.append(trimmed)
        newWord = ""
        dictionary.save(words: words)
    }

    func removeWords(at offsets: IndexSet) {
        words.remove(atOffsets: offsets)
        dictionary.save(words: words)
    }
}

struct SettingsRootView: View {
    @ObservedObject var model: SettingsViewModel
    @ObservedObject var history: HistoryStore
    let onSettingsChanged: () -> Void

    var body: some View {
        TabView {
            generalTab.tabItem { Label("General", systemImage: "gearshape") }
            promptTab.tabItem { Label("Prompt", systemImage: "text.quote") }
            dictionaryTab.tabItem { Label("Dictionary", systemImage: "character.book.closed") }
            historyTab.tabItem { Label("History", systemImage: "clock") }
        }
        .padding()
        .frame(width: 520, height: 420)
        .onDisappear {
            model.save()
            onSettingsChanged()
        }
    }

    private var generalTab: some View {
        Form {
            Section("OpenRouter") {
                SecureField("API key", text: $model.apiKey)
                HStack {
                    Button("ทดสอบ key") { model.testKey() }
                    if let result = model.keyTestResult {
                        Text(result).font(.caption)
                    }
                }
                Picker("โมเดล", selection: $model.model) {
                    Text(SettingsStore.defaultModel).tag(SettingsStore.defaultModel)
                    Text(SettingsStore.alternateModel).tag(SettingsStore.alternateModel)
                    Text("กำหนดเอง…").tag("custom")
                }
                if model.model == "custom" {
                    TextField("model id เช่น vendor/model-name", text: $model.customModel)
                }
            }
            Section("การอัดเสียง") {
                Picker("Hotkey", selection: $model.hotkey) {
                    ForEach(HotkeyKey.allCases, id: \.self) { key in
                        Text(key.displayName).tag(key)
                    }
                }
                Slider(value: $model.maxRecordingSeconds, in: 30...300, step: 10) {
                    Text("เพดานเวลาอัด: \(Int(model.maxRecordingSeconds)) วิ")
                }
            }
        }
        .formStyle(.grouped)
        .onChange(of: model.hotkey) {
            model.save()
            onSettingsChanged()
        }
        .onChange(of: model.model) { model.save() }
        .onChange(of: model.maxRecordingSeconds) { model.save() }
        .onSubmit {
            model.save()
            onSettingsChanged()
        }
    }

    private var promptTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextEditor(text: $model.systemPrompt)
                .font(.body.monospaced())
                .frame(minHeight: 260)
            HStack {
                Button("คืนค่า default (v2-strict)") {
                    model.systemPrompt = SettingsStore.defaultSystemPrompt
                    model.save()
                }
                Spacer()
                Button("บันทึก") { model.save() }
            }
        }
        .padding(.top, 8)
    }

    private var dictionaryTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            List {
                ForEach(model.words, id: \.self) { word in
                    Text(word)
                }
                .onDelete { model.removeWords(at: $0) }
            }
            HStack {
                TextField("เพิ่มคำศัพท์…", text: $model.newWord)
                    .onSubmit { model.addWord() }
                Button("เพิ่ม") { model.addWord() }
            }
            Text("ไฟล์: ~/Library/Application Support/pood/dictionary.txt (แก้ตรง ๆ ได้ โหลดใหม่ทุกครั้งก่อนส่ง)")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.top, 8)
    }

    private var historyTab: some View {
        List(history.entries) { entry in
            VStack(alignment: .leading, spacing: 4) {
                Text(entry.text).lineLimit(3)
                HStack {
                    Text(entry.timestamp, style: .time)
                    Text(entry.model)
                    Text(String(format: "%.1f วิ", entry.latency))
                    Spacer()
                    Button("คัดลอก") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(entry.text, forType: .string)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .padding(.vertical, 2)
        }
    }
}
