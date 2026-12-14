#if os(macOS)
    import AppKit
    import Carbon.HIToolbox

    /// Global shortcut that reports press and release, so one key can both
    /// toggle (tap) and push-to-talk (hold). Needs no permission.
    public final class DictationHotKey {
        public var onPress: () -> Void = {}
        public var onRelease: () -> Void = {}

        private var hotKey: EventHotKeyRef?
        private var handler: EventHandlerRef?
        private let identifier: UInt32
        private static var nextIdentifier: UInt32 = 1
        private static let signature: OSType = 0x5950_4E47 // 'YPNG'

        public init() {
            identifier = Self.nextIdentifier
            Self.nextIdentifier += 1
        }

        deinit { unregister() }

        /// False when another app already owns the shortcut.
        @discardableResult
        public func register(keyCode: Int, modifiers: NSEvent.ModifierFlags) -> Bool {
            unregister()
            var specs = [
                EventTypeSpec(
                    eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
                EventTypeSpec(
                    eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased)),
            ]
            InstallEventHandler(
                GetApplicationEventTarget(),
                { _, event, context in
                    guard let event, let context else { return OSStatus(eventNotHandledErr) }
                    return Unmanaged<DictationHotKey>.fromOpaque(context).takeUnretainedValue()
                        .handle(event)
                }, specs.count, &specs, Unmanaged.passUnretained(self).toOpaque(), &handler)

            var carbon: UInt32 = 0
            if modifiers.contains(.command) { carbon |= UInt32(cmdKey) }
            if modifiers.contains(.option) { carbon |= UInt32(optionKey) }
            if modifiers.contains(.control) { carbon |= UInt32(controlKey) }
            if modifiers.contains(.shift) { carbon |= UInt32(shiftKey) }
            let status = RegisterEventHotKey(
                UInt32(keyCode), carbon, EventHotKeyID(signature: Self.signature, id: identifier),
                GetApplicationEventTarget(), 0, &hotKey)
            if status != noErr { unregister() }
            return status == noErr
        }

        public func unregister() {
            if let hotKey { UnregisterEventHotKey(hotKey) }
            if let handler { RemoveEventHandler(handler) }
            hotKey = nil
            handler = nil
        }

        private func handle(_ event: EventRef) -> OSStatus {
            var pressed = EventHotKeyID()
            let status = GetEventParameter(
                event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                nil, MemoryLayout<EventHotKeyID>.size, nil, &pressed)
            guard status == noErr, pressed.signature == Self.signature, pressed.id == identifier
            else { return OSStatus(eventNotHandledErr) }
            let isPress = GetEventKind(event) == UInt32(kEventHotKeyPressed)
            DispatchQueue.main.async { isPress ? self.onPress() : self.onRelease() }
            return noErr
        }
    }
#endif
