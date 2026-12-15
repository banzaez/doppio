import AppIntents
import Foundation

/// Общий мост доступа к активному состоянию Doppio для macOS Shortcuts (AppIntents)
@MainActor
public final class DoppioSharedState {
    public static let shared = DoppioSharedState()
    public weak var state: DoppioState?

    private init() {}
}

/// Переключить режим бодрствования Doppio
public struct ToggleKeepAwakeIntent: AppIntent {
    public static let title: LocalizedStringResource = "Toggle Keep Awake"
    public static let description = IntentDescription("Toggles Doppio keep-awake mode on or off.")
    public static let openAppWhenRun: Bool = false

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        if let state = DoppioSharedState.shared.state {
            state.toggle()
            await state.flushAssertionSync()
        }
        return .result()
    }
}

/// Включить режим бодрствования Doppio (опционально с длительностью в минутах)
public struct ActivateKeepAwakeIntent: AppIntent {
    public static let title: LocalizedStringResource = "Keep Mac Awake"
    public static let description = IntentDescription("Activates Doppio keep-awake mode indefinitely or for a specific number of minutes.")
    public static let openAppWhenRun: Bool = false

    @Parameter(title: "Minutes", inclusiveRange: (1, 720))
    public var minutes: Int?

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        if let state = DoppioSharedState.shared.state {
            if let minutes {
                state.activateCustom(minutes: minutes)
            } else {
                state.activate(preset: .indefinite)
            }
            await state.flushAssertionSync()
        }
        return .result()
    }
}

/// Выключить режим бодрствования Doppio
public struct DeactivateKeepAwakeIntent: AppIntent {
    public static let title: LocalizedStringResource = "Allow Mac to Sleep"
    public static let description = IntentDescription("Deactivates Doppio and allows your Mac to sleep normally.")
    public static let openAppWhenRun: Bool = false

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        if let state = DoppioSharedState.shared.state {
            state.deactivate(reason: .userDisabled)
            await state.flushAssertionSync()
        }
        return .result()
    }
}

/// Провайдер быстрых команд Doppio для приложения «Команды» (Shortcuts) и Spotlight
public struct DoppioShortcutsProvider: AppShortcutsProvider {
    public static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ToggleKeepAwakeIntent(),
            phrases: [
                "Toggle \(.applicationName)",
                "Switch \(.applicationName)"
            ],
            shortTitle: "Toggle Keep Awake",
            systemImageName: "cup.and.saucer.fill"
        )
        AppShortcut(
            intent: ActivateKeepAwakeIntent(),
            phrases: [
                "Keep Mac awake with \(.applicationName)",
                "Start \(.applicationName)"
            ],
            shortTitle: "Keep Mac Awake",
            systemImageName: "bolt.fill"
        )
        AppShortcut(
            intent: DeactivateKeepAwakeIntent(),
            phrases: [
                "Allow sleep with \(.applicationName)",
                "Stop \(.applicationName)"
            ],
            shortTitle: "Allow Mac to Sleep",
            systemImageName: "moon.zzz"
        )
    }
}
