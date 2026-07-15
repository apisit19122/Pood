import AppKit
import ApplicationServices

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?

    private let settings = SettingsStore()
    private let dictionary = DictionaryStore()
    private let history = HistoryStore()
    private let recorder = AudioRecorder()
    private let injector = TextInjector()
    private let overlay = OverlayPanel()

    private var controller: DictationController?
    private var hotkeyManager: HotkeyManager?
    private var settingsWindow: SettingsWindowController?
    private var onboardingWindow: OnboardingWindowController?
    private var tapRunning = false
    private var onboardingPollTimer: Timer?

    public override init() { super.init() }

    public func applicationDidFinishLaunching(_ notification: Notification) {
        let client = OpenRouterClient(settings: settings)
        let service = TranscriptionService(client: client)
        let controller = DictationController(
            recorder: recorder,
            transcriber: service,
            injector: injector,
            overlay: overlay,
            settings: settings,
            dictionary: dictionary,
            history: history
        )
        self.controller = controller

        let hotkeyManager = HotkeyManager(hotkey: settings.hotkey)
        hotkeyManager.onHotkeyDown = { [weak controller] in controller?.hotkeyDown() }
        hotkeyManager.onHotkeyUp = { [weak controller] in controller?.hotkeyUp() }
        hotkeyManager.onEscape = { [weak controller] in controller?.cancel() }
        hotkeyManager.shouldCaptureEscape = { [weak controller] in
            controller?.isActive ?? false
        }
        self.hotkeyManager = hotkeyManager

        startTapIfPossible()
        setUpStatusItem()

        if !settings.onboardingCompleted {
            showOnboarding()
        }
    }

    private func startTapIfPossible() {
        tapRunning = hotkeyManager?.start() ?? false
        updateStatusIcon()
    }

    // MARK: - Status item

    private func setUpStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem = item
        updateStatusIcon()
        rebuildStatusMenu()
    }

    private func updateStatusIcon() {
        // สิทธิ์หาย (สร้าง tap ไม่ได้) → เปลี่ยน icon เป็นสถานะเตือน (SPEC ข้อ 9)
        let symbol = tapRunning ? "mic.fill" : "mic.slash.circle.fill"
        statusItem?.button?.image = NSImage(
            systemSymbolName: symbol,
            accessibilityDescription: "Pood"
        )
    }

    private func rebuildStatusMenu() {
        let menu = NSMenu()
        if !tapRunning {
            let warnItem = NSMenuItem(
                title: "⚠️ ยังไม่มีสิทธิ์ Accessibility — คลิกเพื่อตั้งค่า",
                action: #selector(openOnboardingForPermissions),
                keyEquivalent: ""
            )
            warnItem.target = self
            menu.addItem(warnItem)
            menu.addItem(.separator())
        }
        let settingsItem = NSMenuItem(
            title: "เปิด Settings…",
            action: #selector(openSettings),
            keyEquivalent: ","
        )
        settingsItem.target = self
        menu.addItem(settingsItem)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(
            title: "ออกจากแอป",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        ))
        statusItem?.menu = menu
    }

    // MARK: - Windows

    @objc private func openSettings() {
        if settingsWindow == nil {
            settingsWindow = SettingsWindowController(
                settings: settings,
                dictionary: dictionary,
                history: history,
                onSettingsChanged: { [weak self] in self?.applySettingsChange() }
            )
        }
        settingsWindow?.show()
    }

    @objc private func openOnboardingForPermissions() {
        showOnboarding()
    }

    private func showOnboarding() {
        if onboardingWindow == nil {
            onboardingWindow = OnboardingWindowController(
                settings: settings,
                history: history,
                onFinished: { [weak self] in
                    self?.onboardingWindow?.close()
                    self?.startTapIfPossible()
                    self?.rebuildStatusMenu()
                }
            )
        }
        onboardingWindow?.show()
        // ระหว่าง onboarding ต้องลอง start tap เป็นระยะ — ขั้นทดลองพูด (ขั้น 5) ต้องใช้ hotkey จริง
        pollTapDuringOnboarding()
    }

    private func pollTapDuringOnboarding() {
        guard !tapRunning, onboardingPollTimer == nil else { return }
        onboardingPollTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.pollTapTick()
            }
        }
    }

    private func pollTapTick() {
        if tapRunning {
            stopOnboardingPoll()
            return
        }
        if AXIsProcessTrusted() {
            startTapIfPossible()
            rebuildStatusMenu()
            if tapRunning { stopOnboardingPoll() }
        }
    }

    private func stopOnboardingPoll() {
        onboardingPollTimer?.invalidate()
        onboardingPollTimer = nil
    }

    private func applySettingsChange() {
        hotkeyManager?.updateHotkey(settings.hotkey)
        if !tapRunning {
            startTapIfPossible()
        }
        rebuildStatusMenu()
    }
}
