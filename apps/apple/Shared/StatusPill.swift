#if os(macOS)
    import AppKit
    import Combine
    import SwiftUI

    /// The floating "pill": a small always-on-top capsule that shows what a
    /// dictation is doing while you work in another app.
    ///
    /// Three details matter, and each one hides the pill when it is wrong:
    /// - `NSPanel.hidesOnDeactivate` defaults to true, so the panel would vanish
    ///   exactly when another app has focus, which is when it is needed.
    /// - `.nonactivatingPanel` + `orderFrontRegardless()` show it without taking
    ///   focus, so the text can still be typed into the app underneath.
    /// - The collection behavior lets it follow every Space and full-screen app.
    @MainActor
    final class StatusPillController {
        static let size = NSSize(width: 380, height: 72)

        let panel: NSPanel
        private var subscription: AnyCancellable?

        init(model: AppModel) {
            panel = NSPanel(
                contentRect: NSRect(origin: .zero, size: Self.size),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered, defer: false)
            panel.level = .statusBar
            panel.hidesOnDeactivate = false
            panel.isReleasedWhenClosed = false
            panel.collectionBehavior = [
                .canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle,
            ]
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.title = "Yapping status"
            panel.contentView = FirstMouseHostingView(
                rootView: StatusPillView().environmentObject(model))

            subscription = model.$pill
                .removeDuplicates()
                .receive(on: RunLoop.main)
                .sink { [weak self] state in self?.update(state) }
        }

        private func update(_ state: PillState) {
            guard state != .hidden else {
                panel.orderOut(nil)
                return
            }
            if !panel.isVisible { panel.setFrameOrigin(Self.origin(on: Self.activeScreen)) }
            panel.orderFrontRegardless()
        }

        /// The screen the user is working on, going by the pointer.
        private static var activeScreen: NSRect {
            let pointer = NSEvent.mouseLocation
            let screen = NSScreen.screens.first { NSMouseInRect(pointer, $0.frame, false) }
            return (screen ?? NSScreen.main)?.visibleFrame ?? .zero
        }

        /// Bottom center, just above the Dock.
        static func origin(on visibleFrame: NSRect) -> NSPoint {
            NSPoint(x: visibleFrame.midX - size.width / 2, y: visibleFrame.minY + 12)
        }
    }

    /// The panel is never the key window, so its buttons must accept the click
    /// that a normal window would only use to focus itself.
    private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
        override func acceptsFirstMouse(for _: NSEvent?) -> Bool { true }
    }

    struct StatusPillView: View {
        @EnvironmentObject private var model: AppModel

        var body: some View {
            HStack(spacing: 10) { content }
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .frame(height: 40)
                .background(Capsule().fill(Color.black.opacity(0.88)))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.16)))
                .shadow(color: .black.opacity(0.3), radius: 8, y: 3)
                .opacity(model.pill == .hidden ? 0 : 1) // no empty capsule while closing
                .frame(width: StatusPillController.size.width, height: StatusPillController.size.height)
                .accessibilityElement(children: .contain)
        }

        @ViewBuilder private var content: some View {
            switch model.pill {
            case .hidden:
                EmptyView()
            case .recording:
                button("xmark", "Cancel", tint: .white.opacity(0.18), action: model.cancelRecording)
                Waveform(levels: model.levels)
                Text(Self.clock(model.elapsed)).monospacedDigit()
                button("stop.fill", "Finish", tint: .red, action: model.toggleRecording)
            case .processing:
                ProgressView().controlSize(.small).colorScheme(.dark)
                Text(model.status).lineLimit(1)
            case let .done(message):
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                Text(message).lineLimit(1)
            case let .failed(message):
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
                Text(message).font(.system(size: 12, weight: .medium)).lineLimit(2)
            }
        }

        private func button(
            _ symbol: String, _ label: String, tint: Color, action: @escaping () -> Void
        ) -> some View {
            Button(action: action) {
                Image(systemName: symbol)
                    .font(.system(size: 10, weight: .bold))
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(tint))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
        }

        static func clock(_ seconds: Double) -> String {
            String(format: "%d:%02d", Int(seconds) / 60, Int(seconds) % 60)
        }
    }

    private struct Waveform: View {
        let levels: [Double]

        var body: some View {
            HStack(spacing: 2) {
                ForEach(levels.indices, id: \.self) { index in
                    // Squared: speech sits in the upper half of the scale.
                    Capsule().frame(width: 3, height: 3 + 21 * levels[index] * levels[index])
                }
            }
            .frame(height: 24)
            .animation(.linear(duration: 0.05), value: levels)
            .accessibilityHidden(true)
        }
    }
#endif
