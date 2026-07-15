import AppKit
import ApplicationServices
import AVFoundation
import SwiftUI

@MainActor
public final class OnboardingWindowController: NSWindowController {
    public init(settings: SettingsStore, history: HistoryStore, onFinished: @escaping () -> Void) {
        let view = OnboardingView(settings: settings, history: history, onFinished: onFinished)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 380),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "ตั้งค่า Pood ครั้งแรก"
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

struct OnboardingView: View {
    let settings: SettingsStore
    @ObservedObject var history: HistoryStore
    let onFinished: () -> Void

    @State private var step = 1
    @State private var apiKey = ""
    @State private var keyStatus: String?
    @State private var keyValid = false
    @State private var micGranted = false
    @State private var axTrusted = AXIsProcessTrusted()

    private let axPollTimer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("ขั้นที่ \(step) จาก 5").font(.headline)
            stepContent
            Spacer()
            navigationButtons
        }
        .padding(24)
        .frame(width: 480, height: 380)
    }

    @ViewBuilder
    private var stepContent: some View {
        switch step {
        case 1: apiKeyStep
        case 2: microphoneStep
        case 3: accessibilityStep
        case 4: globeKeyStep
        default: firstDictationStep
        }
    }

    private var apiKeyStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("1. กรอก OpenRouter API key").font(.title3.bold())
            SecureField("sk-or-…", text: $apiKey)
            Button("ทดสอบ key") {
                keyStatus = "กำลังทดสอบ…"
                let key = apiKey
                Task {
                    let ok = await OpenRouterClient(settings: settings).validateKey(key)
                    keyValid = ok
                    keyStatus = ok ? "✓ ใช้งานได้ — บันทึกลง Keychain แล้ว" : "✗ key ไม่ถูกต้อง"
                    if ok { settings.apiKey = key }
                }
            }
            if let keyStatus { Text(keyStatus).font(.caption) }
        }
    }

    private var microphoneStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("2. อนุญาตใช้ไมโครโฟน").font(.title3.bold())
            Text("Pood ใช้ไมค์เพื่ออัดเสียงพูดสำหรับถอดข้อความ — เสียงไม่ถูกเก็บถาวร")
            Button("ขอสิทธิ์ไมโครโฟน") {
                AVCaptureDevice.requestAccess(for: .audio) { granted in
                    Task { @MainActor in micGranted = granted }
                }
            }
            if micGranted { Text("✓ ได้รับสิทธิ์แล้ว").font(.caption) }
        }
    }

    private var accessibilityStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("3. เปิดสิทธิ์ Accessibility").font(.title3.bold())
            Text("จำเป็นสำหรับจับ hotkey และวางข้อความลงแอปอื่น")
            Button("เปิด System Settings → Accessibility") {
                let url = URL(
                    string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
                )!
                NSWorkspace.shared.open(url)
            }
            Text(axTrusted ? "✓ ได้รับสิทธิ์แล้ว — ไปต่อได้เลย" : "รอเปิดสิทธิ์… (แอปจะตรวจให้เองทุก 1 วิ)")
                .font(.caption)
                .onReceive(axPollTimer) { _ in
                    axTrusted = AXIsProcessTrusted()
                    if axTrusted && step == 3 { step = 4 }
                }
        }
    }

    private var globeKeyStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("4. ตั้งค่าปุ่ม 🌐").font(.title3.bold())
            if settings.hotkey == .fn {
                Text("""
                ไปที่ System Settings → Keyboard → ตั้ง "Press 🌐 key to" = Do Nothing
                เพื่อไม่ให้ระบบเด้ง emoji picker/เปลี่ยนภาษาตอนกด hotkey
                """)
            } else {
                Text("hotkey ปัจจุบันไม่ใช่ Fn — ข้ามขั้นนี้ได้เลย")
            }
        }
    }

    private var firstDictationStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("5. ทดลองพูดครั้งแรก").font(.title3.bold())
            Text("คลิกช่องข้างล่าง แล้วกด \(settings.hotkey.displayName) ค้างไว้ พูดสั้น ๆ แล้วปล่อย")
            TextField("ข้อความจะโผล่ที่นี่…", text: .constant(""))
            if history.entries.isEmpty {
                Text("รอผลถอดเสียงแรก…").font(.caption).foregroundStyle(.secondary)
            } else {
                Text("✓ สำเร็จ! ได้ข้อความ: \(history.entries[0].text)").font(.caption)
            }
        }
    }

    private var navigationButtons: some View {
        HStack {
            if step > 1 {
                Button("ย้อนกลับ") { step -= 1 }
            }
            Spacer()
            if step < 5 {
                Button("ถัดไป") { step += 1 }
                    .disabled(step == 1 && !keyValid)
            } else {
                Button("เสร็จสิ้น") {
                    settings.onboardingCompleted = true
                    onFinished()
                }
                .disabled(history.entries.isEmpty)
            }
        }
    }
}
