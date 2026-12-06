import Carbon.HIToolbox
import Foundation
import os

/// Протокол сервиса глобального горячего сочетания клавиш (⌥⌘D)
@MainActor
public protocol GlobalHotkeyManaging: AnyObject {
    var isEnabled: Bool { get set }
    var onHotkeyPressed: (@MainActor () -> Void)? { get set }
    func start()
    func stop()
}

/// Сервис глобальной горячей клавиши (⌥⌘D) на базе Carbon HIToolbox (не требует прав Accessibility)
@MainActor
public final class GlobalHotkeyService: GlobalHotkeyManaging {
    public static let shared = GlobalHotkeyService()

    private let logger = Logger(subsystem: "com.doppio.app", category: "GlobalHotkey")
    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?

    public var isEnabled: Bool = true {
        didSet {
            guard isEnabled != oldValue else { return }
            if isEnabled {
                start()
            } else {
                stop()
            }
        }
    }

    public var onHotkeyPressed: (@MainActor () -> Void)?

    private init() {}

    isolated deinit {
        stop()
    }

    public func start() {
        guard isEnabled,
              Bundle.main.bundleIdentifier != nil,
              hotKeyRef == nil else {
            return
        }

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let userData = Unmanaged.passUnretained(self).toOpaque()
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, userData -> OSStatus in
                guard let userData else { return noErr }
                let service = Unmanaged<GlobalHotkeyService>.fromOpaque(userData).takeUnretainedValue()
                Task { @MainActor in
                    service.handleHotkeyEvent()
                }
                return noErr
            },
            1,
            &eventType,
            userData,
            &eventHandlerRef
        )

        guard status == noErr else {
            logger.error("Не удалось установить EventHandler для горячей клавиши: \(status)")
            return
        }

        let hotKeyID = EventHotKeyID(signature: OSType(0x444F5050), id: 1) // 'DOPP'
        let modifiers = UInt32(optionKey | cmdKey)
        let regStatus = RegisterEventHotKey(
            UInt32(kVK_ANSI_D),
            modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )

        if regStatus == noErr {
            logger.info("Глобальная горячая клавиша ⌥⌘D зарегистрирована")
        } else {
            logger.error("Не удалось зарегистрировать ⌥⌘D: \(regStatus)")
            stop()
        }
    }

    public func stop() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
            self.eventHandlerRef = nil
        }
    }

    private func handleHotkeyEvent() {
        guard isEnabled else { return }
        onHotkeyPressed?()
    }
}
