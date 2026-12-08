import Cocoa
import Carbon

/// Registers system-wide keyboard shortcuts using the Carbon Event Manager.
/// This works even when QuickNotes isn't the frontmost app, and unlike
/// NSEvent global monitors it does not require Accessibility/Input
/// Monitoring permission.
final class GlobalHotKeyManager {
    static let shared = GlobalHotKeyManager()

    private var handlers: [UInt32: () -> Void] = [:]
    private var refs: [UInt32: EventHotKeyRef] = [:]
    private var nextID: UInt32 = 1

    private init() {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: OSType(kEventHotKeyPressed)
        )
        InstallEventHandler(GetEventDispatcherTarget(), { (_, event, _) -> OSStatus in
            var hotKeyID = EventHotKeyID()
            GetEventParameter(
                event,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hotKeyID
            )
            GlobalHotKeyManager.shared.handlers[hotKeyID.id]?()
            return noErr
        }, 1, &eventType, nil, nil)
    }

    /// Registers a global shortcut. `keyCode` uses Carbon virtual key codes
    /// (e.g. kVK_ANSI_N). `modifiers` combines Carbon modifier flags
    /// (e.g. optionKey | shiftKey | cmdKey | controlKey). Returns false if
    /// the combination is unavailable (e.g. taken by another app).
    @discardableResult
    func register(keyCode: UInt32, modifiers: UInt32, action: @escaping () -> Void) -> Bool {
        let id = nextID
        nextID += 1
        var hotKeyRef: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: OSType(0x514E6F74), id: id) // 'QNot'
        let status = RegisterEventHotKey(keyCode, modifiers, hotKeyID, GetEventDispatcherTarget(), 0, &hotKeyRef)
        guard status == noErr, let hotKeyRef else { return false }
        handlers[id] = action
        refs[id] = hotKeyRef
        return true
    }

    func unregisterAll() {
        for ref in refs.values { UnregisterEventHotKey(ref) }
        refs.removeAll()
        handlers.removeAll()
    }
}
