import AppKit
import Carbon

// A keyboard shortcut that needs no macOS permission. It is only switched on while Claude is in front.
final class HotKey {
    private static let signature: OSType = 0x4653_5243 // FSRC
    private let keyCode: Int
    private let modifiers: Int
    private let action: () -> Void
    private var reference: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private(set) var isTaken = false // another app already owns it

    init(keyCode: Int, modifiers: Int, action: @escaping () -> Void) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.action = action
    }

    var isOn: Bool { reference != nil }

    func turnOn() {
        guard reference == nil else { return }
        installHandler()
        let status = RegisterEventHotKey(UInt32(keyCode), UInt32(modifiers), EventHotKeyID(signature: Self.signature, id: 1),
                                         GetApplicationEventTarget(), 0, &reference)
        if status != noErr { reference = nil }
        isTaken = status != noErr
        log.notice("shortcut on: \(status == noErr)")
    }

    func turnOff() {
        guard let reference else { return }
        UnregisterEventHotKey(reference)
        self.reference = nil
        log.notice("shortcut off")
    }

    private func installHandler() {
        guard handler == nil else { return }
        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var identifier = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                           nil, MemoryLayout<EventHotKeyID>.size, nil, &identifier)
            guard status == noErr, identifier.signature == HotKey.signature else { return OSStatus(eventNotHandledErr) }
            let owner = Unmanaged<HotKey>.fromOpaque(context).takeUnretainedValue()
            DispatchQueue.main.async { [weak owner] in owner?.action() }
            return noErr
        }, 1, &pressed, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    deinit {
        turnOff()
        if let handler { RemoveEventHandler(handler) }
    }
}
