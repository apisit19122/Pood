import AppKit
import SwiftUI

@MainActor
public protocol OverlayPresenting: AnyObject {
    var onCancel: (() -> Void)? { get set }
    func show(_ state: OverlayState)
    func hide()
    func updateLevel(_ level: Float)
}

@MainActor
final class OverlayModel: ObservableObject {
    @Published var state: OverlayState = .recording
    @Published var levels: [Float] = []
    @Published var elapsed: TimeInterval = 0

    static let waveformBarCount = 24

    func pushLevel(_ level: Float) {
        levels.append(level)
        if levels.count > Self.waveformBarCount {
            levels.removeFirst(levels.count - Self.waveformBarCount)
        }
    }

    func reset() {
        // prefill ศูนย์ให้เต็มความกว้างตั้งแต่แรก — แถบใหม่ไหลเข้าจากขวาแทนการค่อย ๆ ขยาย
        levels = Array(repeating: 0, count: Self.waveformBarCount)
        elapsed = 0
    }
}

@MainActor
public final class OverlayPanel: OverlayPresenting {
    public var onCancel: (() -> Void)?

    private let panel: NSPanel
    private let model = OverlayModel()
    private var hideTimer: Timer?
    private var elapsedTimer: Timer?

    public init() {
        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 44),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false

        let view = OverlayCapsuleView(model: model) { [weak self] in
            self?.onCancel?()
        }
        panel.contentView = NSHostingView(rootView: view)
    }

    public func show(_ state: OverlayState) {
        hideTimer?.invalidate()
        hideTimer = nil
        if state == .recording {
            model.reset()
            startElapsedTimer()
        } else {
            elapsedTimer?.invalidate()
            elapsedTimer = nil
        }
        model.state = state
        position()
        panel.alphaValue = 1
        panel.orderFrontRegardless()

        if let delay = state.autoHideAfter {
            hideTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
                Task { @MainActor in self?.fadeOut() }
            }
        }
    }

    public func hide() {
        hideTimer?.invalidate()
        hideTimer = nil
        elapsedTimer?.invalidate()
        elapsedTimer = nil
        fadeOut()
    }

    public func updateLevel(_ level: Float) {
        model.pushLevel(level)
    }

    private func startElapsedTimer() {
        elapsedTimer?.invalidate()
        elapsedTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.model.elapsed += 1 }
        }
    }

    private func position() {
        guard let screen = NSScreen.main else { return }
        let width: CGFloat = model.state == .recording ? 200 : 160
        let height: CGFloat = 44
        let x = screen.frame.midX - width / 2
        let y = screen.frame.minY + 40
        panel.setFrame(NSRect(x: x, y: y, width: width, height: height), display: true)
    }

    private func fadeOut() {
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.25
            panel.animator().alphaValue = 0
        }, completionHandler: { [panel] in
            panel.orderOut(nil)
        })
    }
}

struct OverlayCapsuleView: View {
    @ObservedObject var model: OverlayModel
    let onTap: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            content
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black.opacity(0.75), in: Capsule())
        .contentShape(Capsule())
        .onTapGesture(perform: onTap)
    }

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .recording:
            Image(systemName: "mic.fill").foregroundStyle(.white)
            WaveformView(levels: model.levels)
            Text(timeString).font(.caption.monospacedDigit()).foregroundStyle(.white)
        case .transcribing, .retrying:
            ProgressView().controlSize(.small).tint(.white)
            if let message = model.state.message {
                Text(message).font(.caption).foregroundStyle(.white)
            }
        case .success:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .error:
            Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
            Text(model.state.message ?? "").font(.caption).foregroundStyle(.white)
        case .copied:
            Image(systemName: "doc.on.clipboard.fill").foregroundStyle(.orange)
            Text(model.state.message ?? "").font(.caption).foregroundStyle(.white)
        case .silent:
            Image(systemName: "mic.slash.fill").foregroundStyle(.gray)
            Text(model.state.message ?? "").font(.caption).foregroundStyle(.gray)
        }
    }

    private var timeString: String {
        let total = Int(model.elapsed)
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}

struct WaveformView: View {
    let levels: [Float]

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(levels.enumerated()), id: \.offset) { _, level in
                Capsule()
                    .fill(.white.opacity(0.9))
                    .frame(width: 2, height: max(3, CGFloat(level) * 20))
            }
        }
        .frame(height: 20)
        .animation(.linear(duration: 0.05), value: levels)
    }
}
