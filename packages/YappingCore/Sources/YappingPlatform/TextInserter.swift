#if os(macOS)
    import AppKit
    import ApplicationServices
    import Carbon.HIToolbox

    /// Types text into whatever app has focus: clipboard + ⌘V, then puts the
    /// previous clipboard back. Needs the Accessibility permission.
    public enum TextInserter {
        public static var isAllowed: Bool { AXIsProcessTrusted() }

        /// Shows the system prompt that leads to the Accessibility settings.
        public static func requestPermission() {
            let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
        }

        /// False = not allowed to paste; the text is then left on the clipboard.
        @MainActor
        @discardableResult
        public static func insert(_ text: String, restoreClipboard: Bool = true) -> Bool {
            let pasteboard = NSPasteboard.general
            guard isAllowed, let source = CGEventSource(stateID: .combinedSessionState),
                let down = CGEvent(
                    keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true),
                let up = CGEvent(
                    keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false)
            else {
                pasteboard.clearContents()
                pasteboard.setString(text, forType: .string)
                return false
            }

            let saved = restoreClipboard ? snapshot(pasteboard) : nil
            pasteboard.clearContents()
            pasteboard.setString(text, forType: .string)
            if restoreClipboard {
                // Ask clipboard managers to ignore this short-lived entry.
                pasteboard.setData(
                    Data(), forType: .init("org.nspasteboard.TransientType"))
            }
            let written = pasteboard.changeCount

            down.flags = .maskCommand
            up.flags = .maskCommand
            down.post(tap: .cghidEventTap)
            up.post(tap: .cghidEventTap)

            if let saved {
                // The target app reads the clipboard a moment after ⌘V.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                    guard pasteboard.changeCount == written else { return } // user copied something
                    pasteboard.clearContents()
                    pasteboard.writeObjects(saved)
                }
            }
            return true
        }

        private static func snapshot(_ pasteboard: NSPasteboard) -> [NSPasteboardItem] {
            (pasteboard.pasteboardItems ?? []).map { item in
                let copy = NSPasteboardItem()
                for type in item.types {
                    if let data = item.data(forType: type) { copy.setData(data, forType: type) }
                }
                return copy
            }
        }
    }
#endif
