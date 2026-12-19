import AppKit
import Carbon.HIToolbox
import SnapCore

/// Global hotkeys through Carbon's RegisterEventHotKey. This needs no extra
/// permission and does not see any other keystrokes.
final class HotKeyCenter {
    static let shared = HotKeyCenter()

    private var handlers: [UInt32: () -> Void] = [:]
    private var refs: [EventHotKeyRef] = []
    private var nextID: UInt32 = 1
    private var installed = false

    private func installHandlerIfNeeded() {
        guard !installed else { return }
        installed = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ -> OSStatus in
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                           EventParamType(typeEventHotKeyID), nil,
                                           MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
            if status == noErr {
                HotKeyCenter.shared.fire(hotKeyID.id)
            }
            return noErr
        }, 1, &spec, nil, nil)
    }

    func register(keyCode: Int, modifiers: Int, handler: @escaping () -> Void) {
        installHandlerIfNeeded()
        let id = nextID
        nextID += 1
        var ref: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: OSType(0x4542_5354) /* 'EBST' */, id: id)
        let status = RegisterEventHotKey(UInt32(keyCode), UInt32(modifiers), hotKeyID,
                                         GetApplicationEventTarget(), 0, &ref)
        if status == noErr, let ref {
            refs.append(ref)
            handlers[id] = handler
        } else {
            NSLog("\(AppInfo.name): could not register hotkey \(keyCode) (status \(status)); another app may own it")
        }
    }

    func unregisterAll() {
        refs.forEach { UnregisterEventHotKey($0) }
        refs.removeAll()
        handlers.removeAll()
    }

    private func fire(_ id: UInt32) {
        handlers[id]?()
    }
}

/// Default shortcuts. ⌃⌥ is the base; ⌃⌥⇧ for portrait rows.
struct Shortcut {
    let action: SnapAction
    let keyCode: Int
    let modifiers: Int
    let display: String

    static let base = controlKey | optionKey

    static let defaults: [Shortcut] = [
        .init(action: .leftHalf, keyCode: kVK_LeftArrow, modifiers: base, display: "⌃⌥←"),
        .init(action: .rightHalf, keyCode: kVK_RightArrow, modifiers: base, display: "⌃⌥→"),
        .init(action: .topHalf, keyCode: kVK_UpArrow, modifiers: base, display: "⌃⌥↑"),
        .init(action: .bottomHalf, keyCode: kVK_DownArrow, modifiers: base, display: "⌃⌥↓"),
        .init(action: .maximize, keyCode: kVK_Return, modifiers: base, display: "⌃⌥↩"),
        .init(action: .center, keyCode: kVK_ANSI_C, modifiers: base, display: "⌃⌥C"),
        .init(action: .topLeft, keyCode: kVK_ANSI_U, modifiers: base, display: "⌃⌥U"),
        .init(action: .topRight, keyCode: kVK_ANSI_I, modifiers: base, display: "⌃⌥I"),
        .init(action: .bottomLeft, keyCode: kVK_ANSI_J, modifiers: base, display: "⌃⌥J"),
        .init(action: .bottomRight, keyCode: kVK_ANSI_K, modifiers: base, display: "⌃⌥K"),
        .init(action: .firstThird, keyCode: kVK_ANSI_D, modifiers: base, display: "⌃⌥D"),
        .init(action: .middleThird, keyCode: kVK_ANSI_F, modifiers: base, display: "⌃⌥F"),
        .init(action: .lastThird, keyCode: kVK_ANSI_G, modifiers: base, display: "⌃⌥G"),
        .init(action: .firstTwoThirds, keyCode: kVK_ANSI_E, modifiers: base, display: "⌃⌥E"),
        .init(action: .lastTwoThirds, keyCode: kVK_ANSI_T, modifiers: base, display: "⌃⌥T"),
        .init(action: .row1of4, keyCode: kVK_ANSI_1, modifiers: base | shiftKey, display: "⌃⌥⇧1"),
        .init(action: .row2of4, keyCode: kVK_ANSI_2, modifiers: base | shiftKey, display: "⌃⌥⇧2"),
        .init(action: .row3of4, keyCode: kVK_ANSI_3, modifiers: base | shiftKey, display: "⌃⌥⇧3"),
        .init(action: .row4of4, keyCode: kVK_ANSI_4, modifiers: base | shiftKey, display: "⌃⌥⇧4"),
        .init(action: .restore, keyCode: kVK_Delete, modifiers: base, display: "⌃⌥⌫"),
        .init(action: .nextDisplay, keyCode: kVK_RightArrow, modifiers: base | cmdKey, display: "⌃⌥⌘→"),
        .init(action: .growFocused, keyCode: kVK_ANSI_Equal, modifiers: base, display: "⌃⌥="),
        .init(action: .shrinkFocused, keyCode: kVK_ANSI_Minus, modifiers: base, display: "⌃⌥-"),
    ]

    static func display(for action: SnapAction) -> String? {
        defaults.first { $0.action == action }?.display
    }

    static func registerAll() {
        HotKeyCenter.shared.unregisterAll()
        guard Settings.shared.hotkeys else { return }
        for s in defaults {
            HotKeyCenter.shared.register(keyCode: s.keyCode, modifiers: s.modifiers) {
                Snapper.perform(s.action)
            }
        }
    }
}
