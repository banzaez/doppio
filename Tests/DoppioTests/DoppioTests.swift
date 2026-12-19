import Testing
import Foundation
import AppKit
import SwiftUI
@testable import Doppio

@Suite("Doppio Core Tests")
struct DoppioTests {

    private func makeTestDefaults() -> UserDefaults {
        UserDefaults(suiteName: "com.doppio.tests.\(UUID().uuidString)")!
    }

    @Test("Проверка длительностей пресетов")
    func presetDurations() {
        #expect(KeepAwakePreset.indefinite.duration == nil)
        #expect(KeepAwakePreset.minutes15.duration == 15 * 60.0)
        #expect(KeepAwakePreset.minutes30.duration == 30 * 60.0)
        #expect(KeepAwakePreset.hour1.duration == 60 * 60.0)
        #expect(KeepAwakePreset.hours2.duration == 2 * 60 * 60.0)
        #expect(KeepAwakePreset.hours4.duration == 4 * 60 * 60.0)
        #expect(KeepAwakePreset.custom.duration == nil)
    }

    @Test("Проверка модели батареи")
    func batteryInfoFormatting() {
        let charging = BatteryInfo(percentage: 85, isCharging: true, isPluggedIn: true)
        #expect(charging.iconName == "battery.100.bolt")

        let onBattery = BatteryInfo(percentage: 45, isCharging: false, isPluggedIn: false)
        #expect(onBattery.iconName == "battery.50")

        let plugged = BatteryInfo(percentage: 100, isCharging: false, isPluggedIn: true)
        #expect(plugged.iconName == "battery.100")
    }

    @Test("Проверка локализации: Украинский язык")
    func ukrainianLocalization() {
        let l10n = L10n(language: .ukrainian)
        #expect(l10n.statusAwakeIndefinitely == "Бадьорий безстроково")
        #expect(l10n.presetIndefinite == "Безстроково")
        #expect(l10n.modeDisplayAndMac == "Екран і Mac")
        #expect(l10n.modeMacOnly == "Тільки Mac")
        #expect(l10n.settingsTitle == "Налаштування")
        #expect(l10n.quitButton == "Закрити Doppio")
        #expect(l10n.settingsLaunchAtLogin == "Запуск під час входу в систему")
        #expect(l10n.menuMakeIndefinite == "Зробити безстроковим")
    }

    @Test("Проверка локализации: Русский, Английский и Немецкий + плюрализация часов")
    func multiLanguageLocalization() {
        let en = L10n(language: .english)
        #expect(en.statusAwakeIndefinitely == "Awake indefinitely")
        #expect(en.presetIndefinite == "Indefinite")
        #expect(en.modeDisplayAndMac == "Screen & Mac")
        #expect(en.settingsTitle == "Settings")
        #expect(en.presetHours(1) == "1 hour")
        #expect(en.presetHours(5) == "5 hours")

        let ru = L10n(language: .russian)
        #expect(ru.statusAwakeIndefinitely == "Бодрствует бессрочно")
        #expect(ru.modeDisplayAndMac == "Экран и Mac")
        #expect(ru.settingsTitle == "Настройки")
        #expect(ru.presetHours(1) == "1 час")
        #expect(ru.presetHours(2) == "2 часа")
        #expect(ru.presetHours(5) == "5 часов")

        let de = L10n(language: .german)
        #expect(de.statusAwakeIndefinitely == "Dauerhaft aktiv")
        #expect(de.settingsTitle == "Einstellungen")
    }

    @Test("Проверка автоматического определения языка системы по умолчанию")
    func systemLanguageDetection() {
        let detected = AppLanguage.detectSystemLanguageCode()
        #expect(!detected.isEmpty)
        #expect(["en", "uk", "ru", "de", "fr", "es"].contains(detected))
        let defaultLang = AppLanguage.defaultLanguage
        #expect(AppLanguage.allCases.contains(defaultLang))
    }

    @Test("Проверка правильной алфавитной сортировки языков")
    func languageSortingOrder() {
        let expectedOrder: [AppLanguage] = [.german, .english, .spanish, .french, .russian, .ukrainian]
        #expect(AppLanguage.allCases == expectedOrder)
        #expect(AppLanguage.allCases.map(\.displayName) == ["Deutsch", "English", "Español", "Français", "Русский", "Українська"])
    }

    @Test("Проверка порядка режимов и значения по умолчанию")
    @MainActor
    func sleepAssertionTypeOrderAndDefault() {
        #expect(SleepAssertionType.allCases == [.systemOnly, .systemAndDisplay])
        let state = DoppioState(defaults: makeTestDefaults())
        #expect(state.assertionType == .systemOnly)
    }

    @Test("Проверка IOKit SleepAssertionService")
    func sleepAssertionServiceLifeCycle() async {
        let service = SleepAssertionService()

        #expect(await !service.isHoldingAssertion)

        let success = await service.activate(type: .systemOnly, reason: "Unit Test")
        #expect(success)
        #expect(await service.isHoldingAssertion)
        #expect(await service.activeType == .systemOnly)

        // Переключение на другой тип
        let switched = await service.activate(type: .systemAndDisplay, reason: "Unit Test 2")
        #expect(switched)
        #expect(await service.isHoldingAssertion)
        #expect(await service.activeType == .systemAndDisplay)

        // Освобождение
        await service.release()
        #expect(await !service.isHoldingAssertion)
        #expect(await service.activeType == nil)
    }

    @Test("Проверка переключения DoppioState и языка")
    @MainActor
    func doppioStateToggleAndActivation() async {
        let state = DoppioState(defaults: makeTestDefaults())

        #expect(!state.isActive)
        #expect(state.remainingSeconds == nil)

        // Смена языка на украинский
        state.language = .ukrainian
        #expect(state.l10n.presetIndefinite == "Безстроково")

        // Активация на 15 минут
        state.activate(preset: .minutes15)
        #expect(state.isActive)
        #expect(state.selectedPreset == .minutes15)
        #expect(state.totalDurationSeconds == 15 * 60.0)
        #expect(state.remainingSeconds != nil)
        #expect(state.menuBarBadgeText != nil)

        // Быстрое переключение (выключение)
        state.toggle()
        #expect(!state.isActive)
        #expect(state.remainingSeconds == nil)
        #expect(state.menuBarBadgeText == nil)
    }

    @Test("Проверка форматирования времени")
    @MainActor
    func formattingTime() async {
        let state = DoppioState(defaults: makeTestDefaults())

        // По умолчанию без таймера
        #expect(state.formattedRemainingTime == "∞")

        state.activate(preset: .hour1)
        #expect(state.formattedRemainingTime.contains(":"))
    }

    @Test("Проверка размеров окна настроек (адаптивность и отсутствие переполнения)")
    @MainActor
    func settingsFittingDimensions() async {
        let state = DoppioState(defaults: makeTestDefaults())
        let container = SettingsWindowContainer(state: state)
        let hosting = NSHostingView(rootView: container)
        let size = hosting.fittingSize

        // Окно настроек должно иметь ширину 440 и корректную высоту (не 16pt)
        #expect(size.width >= 430 && size.width <= 450)
        #expect(size.height >= 280 && size.height <= 580)

        // Проверяем экран настроек с 6 добавленными приложениями — благодаря адаптивному ScrollView высота компактна и влезает на любой экран
        for i in 1...6 {
            state.addTargetApp(TriggerApp(bundleIdentifier: "com.test.app\(i)", displayName: "Application \(i)"))
        }
        let settingsHosting = NSHostingView(rootView: SettingsView(state: state).frame(width: 400))
        let settingsSize = settingsHosting.fittingSize
        #expect(settingsSize.height >= 320 && settingsSize.height <= 640)
    }

    @Test("Проверка причин деактивации и локализации")
    @MainActor
    func deactivationReasonsLocalization() async {
        let en = L10n(language: .english)
        let ru = L10n(language: .russian)
        let uk = L10n(language: .ukrainian)

        let reasonTimer = DeactivationReason.timerExpired
        #expect(reasonTimer.localized(using: en) == "Timer expired")
        #expect(reasonTimer.localized(using: ru) == "Время таймера истекло")
        #expect(reasonTimer.localized(using: uk) == "Час таймера вичерпано")

        let reasonBattery = DeactivationReason.batteryLow(percentage: 15)
        #expect(reasonBattery.localized(using: en) == "Low battery (15%)")
        #expect(reasonBattery.localized(using: ru) == "Низкий заряд батареи (15%)")
        #expect(reasonBattery.localized(using: uk) == "Низький заряд батареї (15%)")

        let state = DoppioState(defaults: makeTestDefaults())
        state.deactivate(reason: .timerExpired)
        #expect(state.lastDeactivationReason == .timerExpired)
        #expect(state.localizedDeactivationReason != nil)

        state.clearDeactivationReason()
        #expect(state.lastDeactivationReason == nil)
        #expect(state.localizedDeactivationReason == nil)
    }

    // MARK: - Mocks & Dependency Injection Tests

    private actor MockSleepAssertion: SleepAssertionManaging {
        var isHoldingAssertion: Bool = false
        var activeType: SleepAssertionType? = nil
        var shouldSucceed: Bool = true
        var activationDelayNanoseconds: UInt64 = 0
        var activateCallCount: Int = 0

        func setShouldSucceed(_ value: Bool) {
            self.shouldSucceed = value
        }

        func setActivationDelay(milliseconds: UInt64) {
            self.activationDelayNanoseconds = milliseconds * 1_000_000
        }

        func activate(type: SleepAssertionType, reason: String) async -> Bool {
            activateCallCount += 1
            if activationDelayNanoseconds > 0 {
                try? await Task.sleep(nanoseconds: activationDelayNanoseconds)
            }
            guard shouldSucceed else {
                self.isHoldingAssertion = false
                self.activeType = nil
                return false
            }
            self.isHoldingAssertion = true
            self.activeType = type
            return true
        }

        func release() async {
            self.isHoldingAssertion = false
            self.activeType = nil
        }
    }

    @MainActor
    private final class MockBattery: BatteryMonitoring {
        var mockInfo: BatteryInfo?
        var onChange: (@MainActor () -> Void)?

        init(mockInfo: BatteryInfo?) {
            self.mockInfo = mockInfo
        }

        func fetchBatteryInfo() -> BatteryInfo? {
            mockInfo
        }

        func startMonitoring(onChange: @escaping @MainActor () -> Void) {
            self.onChange = onChange
        }

        func stopMonitoring() {
            self.onChange = nil
        }
    }

    @MainActor
    private final class MockLaunchAtLogin: LaunchAtLoginManaging {
        var isEnabled: Bool = false
        var shouldSucceed: Bool = true
        func setEnabled(_ enabled: Bool) -> Bool {
            guard shouldSucceed else { return false }
            self.isEnabled = enabled
            return true
        }
    }

    @MainActor
    private final class MockSmartTrigger: SmartTriggerManaging {
        var onRequestActivation: (@MainActor (SessionTriggerSource) -> Void)?
        var onRequestDeactivation: (@MainActor (DeactivationReason) -> Void)?
        var onSystemDidWake: (@MainActor () -> Void)?
        var onRunningAppsChanged: (@MainActor () -> Void)?
        var externalDisplayConnected: Bool = false
        var runningBundles: Set<String> = []

        func startMonitoring() {}
        func stopMonitoring() {}
        func checkCurrentState() {
            if externalDisplayConnected {
                onRequestActivation?(.externalDisplay)
            }
        }
        func hasExternalDisplayConnected() -> Bool { externalDisplayConnected }
        func runningBundleIdentifiers() -> Set<String> { runningBundles }
        func candidateRunningApps(excluding existingBundleIds: Set<String>) -> [TriggerApp] { [] }
        func triggerApp(from url: URL) -> TriggerApp? { nil }
    }

    @MainActor
    private final class MockNotificationService: AppNotificationManaging {
        var onActionReceived: (@MainActor (NotificationPreExpiryAction) -> Void)?
        var requestAuthCount = 0
        var cancelPendingCount = 0
        func requestAuthorization() async -> Bool {
            requestAuthCount += 1
            return true
        }
        func schedulePreExpiryNotification(title: String, body: String, l10n: L10n) async {}
        func cancelPendingNotifications() async {
            cancelPendingCount += 1
        }
    }

    @Test("Проверка внедрения зависимостей, защиты батареи и событийного триггера питания")
    @MainActor
    func dependencyInjectionAndBatteryProtection() async {
        let mockAssertion = MockSleepAssertion()
        let mockBattery = MockBattery(mockInfo: BatteryInfo(percentage: 80, isCharging: false, isPluggedIn: false))
        let mockLaunch = MockLaunchAtLogin()
        let mockTrigger = MockSmartTrigger()
        let mockNotif = MockNotificationService()

        let state = DoppioState(
            assertionService: mockAssertion,
            batteryMonitor: mockBattery,
            launchAtLoginService: mockLaunch,
            notificationService: mockNotif,
            smartTriggerService: mockTrigger,
            defaults: makeTestDefaults()
        )

        state.batteryThreshold = 20
        state.batteryProtectionEnabled = true
        state.activateOnACPower = true
        state.deactivateOnBattery = true

        // Симулируем подключение адаптера питания через событийный коллбэк IOKit
        mockBattery.mockInfo = BatteryInfo(percentage: 80, isCharging: true, isPluggedIn: true)
        mockBattery.onChange?()

        #expect(state.isActive)
        #expect(state.activeTriggerSource == .acPower)

        // Симулируем отключение адаптера питания
        mockBattery.mockInfo = BatteryInfo(percentage: 80, isCharging: false, isPluggedIn: false)
        mockBattery.onChange?()

        #expect(!state.isActive)
        #expect(state.lastDeactivationReason == .powerDisconnected)

        // Активируем вручную и симулируем разряд батареи ниже порога
        state.activate(preset: .indefinite)
        #expect(state.isActive)

        mockBattery.mockInfo = BatteryInfo(percentage: 15, isCharging: false, isPluggedIn: false)
        mockBattery.onChange?()

        #expect(!state.isActive)
        #expect(state.lastDeactivationReason == .batteryLow(percentage: 15))

        // Проверяем автозапуск через мок
        #expect(!state.isLaunchAtLogin)
        state.toggleLaunchAtLogin()
        #expect(state.isLaunchAtLogin)
    }

    @Test("Проверка протокольных коллбэков уведомлений и умных триггеров без downcasting")
    @MainActor
    func notificationAndSmartTriggerProtocolCallbacks() {
        let mockAssertion = MockSleepAssertion()
        let mockBattery = MockBattery(mockInfo: nil)
        let mockLaunch = MockLaunchAtLogin()
        let mockTrigger = MockSmartTrigger()
        let mockNotif = MockNotificationService()

        let state = DoppioState(
            assertionService: mockAssertion,
            batteryMonitor: mockBattery,
            launchAtLoginService: mockLaunch,
            notificationService: mockNotif,
            smartTriggerService: mockTrigger,
            defaults: makeTestDefaults()
        )

        // Тестируем активацию и деактивацию через внешний монитор
        state.activateOnExternalDisplay = true
        mockTrigger.externalDisplayConnected = true
        mockTrigger.onRequestActivation?(.externalDisplay)
        #expect(state.isActive)
        #expect(state.activeTriggerSource == .externalDisplay)

        mockTrigger.externalDisplayConnected = false
        mockTrigger.onRequestDeactivation?(.externalDisplayDisconnected)
        #expect(!state.isActive)
        #expect(state.lastDeactivationReason == .externalDisplayDisconnected)

        // Тестируем коллбэк от уведомления (перевод в бессрочный режим)
        state.activate(preset: .minutes15)
        #expect(state.remainingSeconds != nil)
        mockNotif.onActionReceived?(.makeIndefinite)
        #expect(state.isActive)
        #expect(state.selectedPreset == .indefinite)
        #expect(state.remainingSeconds == nil)
    }

    @Test("Проверка поведения на настольном Mac (без аккумулятора)")
    @MainActor
    func desktopMacBehavior() async {
        let mockAssertion = MockSleepAssertion()
        let mockBattery = MockBattery(mockInfo: nil) // Desktop Mac (Mac mini, Mac Studio, Mac Pro)
        let mockLaunch = MockLaunchAtLogin()

        let state = DoppioState(
            assertionService: mockAssertion,
            batteryMonitor: mockBattery,
            launchAtLoginService: mockLaunch,
            defaults: makeTestDefaults()
        )

        #expect(state.batteryInfo == nil)

        // Активация должна беспрепятственно работать на Desktop Mac
        state.activate(preset: .minutes30)
        #expect(state.isActive)
        state.deactivate()
        #expect(!state.isActive)
    }

    @Test("Проверка режимов строки меню (MenuBarDisplayStyle) и бейджа")
    @MainActor
    func menuBarDisplayStylesAndBadge() {
        let state = DoppioState(defaults: makeTestDefaults())
        state.activate(preset: .minutes30)
        #expect(state.isActive)

        // 1. Стандартный режим
        state.menuBarDisplayStyle = .standard
        #expect(state.menuBarBadgeText != nil)

        // 2. Только иконка: бейдж времени должен скрываться
        state.menuBarDisplayStyle = .iconOnly
        #expect(state.menuBarBadgeText == nil)

        // Проверка локализованных названий стилей
        let l10n = L10n(language: .english)
        #expect(MenuBarDisplayStyle.standard.title(using: l10n) == "Standard")
        #expect(MenuBarDisplayStyle.iconOnly.title(using: l10n) == "Icon only")
    }

    @Test("Проверка управления целевыми приложениями (App Triggers)")
    @MainActor
    func smartTriggersAppManagement() {
        let state = DoppioState(defaults: makeTestDefaults())
        let app1 = TriggerApp(bundleIdentifier: "com.apple.dt.Xcode", displayName: "Xcode")
        let app2 = TriggerApp(bundleIdentifier: "com.apple.FinalCut", displayName: "Final Cut Pro")

        state.addTargetApp(app1)
        state.addTargetApp(app2)

        #expect(state.targetApps.count == 2)
        #expect(state.targetApps.contains(where: { $0.bundleIdentifier == "com.apple.dt.Xcode" }))

        // Проверка активации по триггеру приложения
        state.activateWithTrigger(.appTrigger(bundleId: app1.bundleIdentifier, appName: app1.displayName))
        #expect(state.isActive)
        #expect(state.activeTriggerSource == .appTrigger(bundleId: app1.bundleIdentifier, appName: app1.displayName))

        // Удаление приложения
        state.removeTargetApp(id: app1.id)
        #expect(!state.targetApps.contains(where: { $0.id == app1.id }))

        state.deactivate(reason: .appTerminated(appName: app1.displayName))
        #expect(!state.isActive)
        #expect(state.lastDeactivationReason == .appTerminated(appName: "Xcode"))
    }

    @Test("Проверка продления сессии и причин деактивации триггеров")
    @MainActor
    func sessionExtensionAndTriggerReasons() {
        let state = DoppioState(defaults: makeTestDefaults())
        state.activate(preset: .minutes15)
        #expect(state.isActive)

        let initialRemaining = state.remainingSeconds ?? 0
        state.extendSession(by: 900) // +15 минут
        let newRemaining = state.remainingSeconds ?? 0
        #expect(newRemaining >= initialRemaining + 890)

        // Проверка локализации новых причин деактивации
        let ru = L10n(language: .russian)
        let en = L10n(language: .english)
        let uk = L10n(language: .ukrainian)

        let reasonApp = DeactivationReason.appTerminated(appName: "Xcode")
        #expect(reasonApp.localized(using: ru) == "Закрыто: Xcode")
        #expect(reasonApp.localized(using: en) == "Closed: Xcode")
        #expect(reasonApp.localized(using: uk) == "Закрито: Xcode")

        let reasonPower = DeactivationReason.powerDisconnected
        #expect(reasonPower.localized(using: ru) == "Отключено питание от сети")
        #expect(reasonPower.localized(using: en) == "AC power disconnected")

        let reasonDisplay = DeactivationReason.externalDisplayDisconnected
        #expect(reasonDisplay.localized(using: ru) == "Внешний дисплей отключен")
        #expect(reasonDisplay.localized(using: en) == "External display disconnected")
    }

    @Test("Проверка монотонного контроллера таймера (SessionTimerController) и Zero-Idle CPU интервалов")
    @MainActor
    func sessionTimerControllerBehavior() async throws {
        let controller = SessionTimerController()

        // При включённом бейдже минут интервал выравнивается по границе минуты (до 60 сек)
        controller.showMinuteBadgeInMenuBar = true
        controller.notifyBeforeExpiry = true
        #expect(controller.nextSleepInterval(for: 75) == 15.0)

        // При отключённом бейдже минут таймер спит напрямую до порога уведомления (remaining - 60)
        controller.showMinuteBadgeInMenuBar = false
        controller.notifyBeforeExpiry = true
        #expect(controller.nextSleepInterval(for: 300) == 240.0)

        // Без уведомления и без бейджа спит всё оставшееся время
        controller.notifyBeforeExpiry = false
        #expect(controller.nextSleepInterval(for: 300) == 300.0)

        // Проверка реального истечения короткого монотонного таймера
        var expired = false
        controller.onExpired = {
            expired = true
        }
        controller.start(duration: 0.05)
        #expect(controller.isRunning)

        for _ in 0..<15 {
            if expired && !controller.isRunning { break }
            try await Task.sleep(for: .milliseconds(40))
        }
        #expect(expired)
        #expect(!controller.isRunning)
    }

    @Test("Проверка локализации бейджа внешнего монитора, кэша иконок и системного пробуждения (didWake)")
    @MainActor
    func wakeNotificationAndBadgeLocalization() {
        let ru = L10n(language: .russian)
        let uk = L10n(language: .ukrainian)
        let en = L10n(language: .english)

        #expect(SessionTriggerSource.externalDisplay.badgeTitle(using: ru) == "Монитор")
        #expect(SessionTriggerSource.externalDisplay.badgeTitle(using: uk) == "Монітор")
        #expect(SessionTriggerSource.externalDisplay.badgeTitle(using: en) == "Display")

        // Проверка кэширования иконок TriggerApp
        let app = TriggerApp(bundleIdentifier: "com.apple.Finder", displayName: "Finder")
        let icon1 = app.appIcon
        let icon2 = app.appIcon
        #expect(icon1 === icon2)

        // Проверка передачи координат статус-бара через DI и реакции на пробуждение системы
        let mockAssertion = MockSleepAssertion()
        let mockBattery = MockBattery(mockInfo: BatteryInfo(percentage: 50, isCharging: false, isPluggedIn: false))
        let mockLaunch = MockLaunchAtLogin()
        let mockTrigger = MockSmartTrigger()
        let mockNotif = MockNotificationService()

        let state = DoppioState(
            assertionService: mockAssertion,
            batteryMonitor: mockBattery,
            launchAtLoginService: mockLaunch,
            notificationService: mockNotif,
            smartTriggerService: mockTrigger,
            defaults: makeTestDefaults()
        )

        // Симулируем пробуждение Mac с подключенным внешним дисплеем
        state.activateOnExternalDisplay = true
        mockTrigger.externalDisplayConnected = true
        mockTrigger.onSystemDidWake?()
        #expect(state.isActive)
        #expect(state.activeTriggerSource == .externalDisplay)
    }

    @Test("Проверка сервиса обновлений (базовое состояние и локализация)")
    @MainActor
    func updateServiceStateAndLocalization() {
        let updater = AppUpdateService()

        #expect(updater.status == .idle)
        #expect(!updater.isChecking)
        #expect(!updater.currentVersion.isEmpty)
        updater.setAutoCheckEnabled(true)

        let ru = L10n(language: .russian)
        let en = L10n(language: .english)

        #expect(ru.menuCheckUpdates == "Проверить обновления...")
        #expect(en.menuCheckUpdates == "Check for Updates...")
        #expect(ru.updateAvailableDesc("1.5.0") == "Доступна новая версия Doppio: v1.5.0")
        #expect(en.updateAvailableDesc("1.5.0") == "A new version of Doppio is available: v1.5.0")
        #expect(ru.updateUpToDateMessage("1.5.0") == "Установлена актуальная версия Doppio v1.5.0.")
    }

    @Test("Проверка локализованного форматирования кастомных минут")
    func formattedCustomMinutesLocalization() {
        let ru = L10n(language: .russian)
        let en = L10n(language: .english)
        let uk = L10n(language: .ukrainian)

        #expect(ru.formattedCustomMinutes(15) == "15 мин")
        #expect(en.formattedCustomMinutes(15) == "15 min")
        #expect(ru.formattedCustomMinutes(90) == "1.5 часа (90 мин)")
        #expect(en.formattedCustomMinutes(90) == "1.5 hours (90 min)")
        #expect(ru.formattedCustomMinutes(135) == "2ч 15м")
        #expect(en.formattedCustomMinutes(135) == "2h 15m")
        #expect(uk.formattedCustomMinutes(135) == "2г 15хв")
        #expect(ru.formattedCustomMinutes(180) == "3 часа")
        #expect(en.formattedCustomMinutes(480) == "8 hours (workday)")
        #expect(en.formattedCustomMinutes(720) == "12 hours")
    }

    @Test("Проверка деактивации при отключении триггеров и обновления customMinutes")
    @MainActor
    func triggerDisableDeactivationAndCustomMinutesLiveUpdate() {
        let mockAssertion = MockSleepAssertion()
        let mockBattery = MockBattery(mockInfo: nil)
        let mockLaunch = MockLaunchAtLogin()
        let mockTrigger = MockSmartTrigger()
        let mockNotif = MockNotificationService()

        let state = DoppioState(
            assertionService: mockAssertion,
            batteryMonitor: mockBattery,
            launchAtLoginService: mockLaunch,
            notificationService: mockNotif,
            smartTriggerService: mockTrigger,
            defaults: makeTestDefaults()
        )

        // 1. Отключение appTriggersEnabled завершает активную appTrigger-сессию
        let xcode = TriggerApp(bundleIdentifier: "com.apple.dt.Xcode", displayName: "Xcode")
        mockTrigger.runningBundles = ["com.apple.dt.Xcode"]
        state.appTriggersEnabled = true
        state.addTargetApp(xcode)
        #expect(state.isActive)
        #expect(state.activeTriggerSource == .appTrigger(bundleId: xcode.bundleIdentifier, appName: xcode.displayName))

        state.appTriggersEnabled = false
        #expect(!state.isActive)
        #expect(state.lastDeactivationReason == .userDisabled)

        // 2. Удаление последнего запущенного приложения из targetApps завершает appTrigger-сессию
        state.appTriggersEnabled = true
        #expect(state.isActive)
        state.removeTargetApp(id: xcode.id)
        #expect(!state.isActive)
        #expect(state.lastDeactivationReason == .userDisabled)

        // 3. Отключение activateOnExternalDisplay завершает externalDisplay-сессию
        mockTrigger.externalDisplayConnected = true
        state.activateOnExternalDisplay = true
        #expect(state.isActive)
        #expect(state.activeTriggerSource == .externalDisplay)

        state.activateOnExternalDisplay = false
        #expect(!state.isActive)
        #expect(state.lastDeactivationReason == .userDisabled)

        // 4. Изменение customMinutes во время активного custom-таймера обновляет длительность
        state.customMinutes = 20
        state.activate(preset: .custom)
        #expect(state.isActive)
        #expect(state.totalDurationSeconds == 20 * 60.0)

        state.customMinutes = 35
        #expect(state.isActive)
        #expect(state.totalDurationSeconds == 35 * 60.0)
        #expect((state.remainingSeconds ?? 0) > 30 * 60.0)
    }

    @Test("Сериализация ассершенов (защита от race condition) и откат при ошибке IOKit")
    @MainActor
    func assertionSerializationAndFailureRollback() async throws {
        let mockAssertion = MockSleepAssertion()
        let mockNotif = MockNotificationService()
        await mockAssertion.setActivationDelay(milliseconds: 30)

        let state = DoppioState(
            assertionService: mockAssertion,
            batteryMonitor: MockBattery(mockInfo: nil),
            launchAtLoginService: MockLaunchAtLogin(),
            notificationService: mockNotif,
            smartTriggerService: MockSmartTrigger(),
            defaults: makeTestDefaults()
        )

        // Быстрая последовательность activate -> deactivate -> activate
        state.activate(preset: .indefinite)
        state.deactivate(reason: .userDisabled)
        state.activate(preset: .minutes15)

        await state.flushAssertionSync()
        #expect(state.isActive)
        #expect(await mockAssertion.isHoldingAssertion)

        // Быстрая последовательность activate -> deactivate
        state.deactivate(reason: .userDisabled)
        await state.flushAssertionSync()
        #expect(!state.isActive)
        #expect(await !mockAssertion.isHoldingAssertion)

        // Ошибка создания ассершена должна откатывать состояние isActive и отменять уведомления
        let cancelCountBefore = mockNotif.cancelPendingCount
        await mockAssertion.setActivationDelay(milliseconds: 0)
        await mockAssertion.setShouldSucceed(false)
        state.activate(preset: .indefinite)
        await state.flushAssertionSync()
        #expect(!state.isActive)
        #expect(await !mockAssertion.isHoldingAssertion)
        #expect(mockNotif.cancelPendingCount == cancelCountBefore + 1)
    }

    @Test("Проверка extendSession при неактивной сессии и activateCustom с клампингом")
    @MainActor
    func extendInactiveSessionAndCustomClamping() {
        let state = DoppioState(
            assertionService: MockSleepAssertion(),
            batteryMonitor: MockBattery(mockInfo: nil),
            launchAtLoginService: MockLaunchAtLogin(),
            notificationService: MockNotificationService(),
            smartTriggerService: MockSmartTrigger(),
            defaults: makeTestDefaults()
        )

        state.customMinutes = 45
        // При неактивной сессии extendSession(by: 900) должен запустить сессию ровно на 15 мин, не трогая customMinutes
        state.extendSession(by: 900)
        #expect(state.isActive)
        #expect(state.totalDurationSeconds == 900)
        #expect(state.customMinutes == 45)

        // Клампинг activateCustom
        state.activateCustom(minutes: 0)
        #expect(state.customMinutes == 1)
        #expect(state.totalDurationSeconds == 60)

        state.activateCustom(minutes: 999)
        #expect(state.customMinutes == 720)
        #expect(state.totalDurationSeconds == 720 * 60.0)
    }

    @Test("Проверка персистентности и границ DoppioSettingsStore")
    @MainActor
    func settingsStorePersistenceAndBounds() {
        let suiteName = "com.doppio.tests.store.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        let store = DoppioSettingsStore(defaults: defaults)

        store.assertionType = .systemAndDisplay
        store.menuBarDisplayStyle = .iconOnly
        store.batteryThreshold = 99
        store.customMinutes = -5

        #expect(store.assertionType == .systemAndDisplay)
        #expect(store.menuBarDisplayStyle == .iconOnly)
        #expect(store.batteryThreshold == 20) // вне диапазона 5...50 -> дефолт 20
        #expect(store.customMinutes == 45)    // <= 0 -> дефолт 45
    }

    @Test("Проверка отображения ошибки автозапуска (LaunchAtLogin)")
    @MainActor
    func launchAtLoginErrorFeedback() {
        let mockLaunch = MockLaunchAtLogin()
        mockLaunch.shouldSucceed = false

        let state = DoppioState(
            assertionService: MockSleepAssertion(),
            batteryMonitor: MockBattery(mockInfo: nil),
            launchAtLoginService: mockLaunch,
            notificationService: MockNotificationService(),
            smartTriggerService: MockSmartTrigger(),
            defaults: makeTestDefaults()
        )

        #expect(!state.launchAtLoginError)
        state.toggleLaunchAtLogin()
        #expect(!state.isLaunchAtLogin)
        #expect(state.launchAtLoginError)

        mockLaunch.shouldSucceed = true
        state.toggleLaunchAtLogin()
        #expect(state.isLaunchAtLogin)
        #expect(!state.launchAtLoginError)
    }

    @MainActor
    private final class MockGlobalHotkey: GlobalHotkeyManaging {
        var isEnabled: Bool = true
        var onHotkeyPressed: (@MainActor () -> Void)?
        var startCount = 0
        var stopCount = 0
        func start() { startCount += 1 }
        func stop() { stopCount += 1 }
    }

    @Test("Проверка глобального шортката (⌃⌥⌘D) через DI")
    @MainActor
    func globalHotkeyToggle() {
        let mockHotkey = MockGlobalHotkey()
        let state = DoppioState(
            assertionService: MockSleepAssertion(),
            batteryMonitor: MockBattery(mockInfo: nil),
            launchAtLoginService: MockLaunchAtLogin(),
            notificationService: MockNotificationService(),
            smartTriggerService: MockSmartTrigger(),
            globalHotkeyService: mockHotkey,
            defaults: makeTestDefaults()
        )

        #expect(mockHotkey.startCount == 1)
        #expect(!state.isActive)

        mockHotkey.onHotkeyPressed?()
        #expect(state.isActive)

        mockHotkey.onHotkeyPressed?()
        #expect(!state.isActive)

        state.globalHotkeyEnabled = false
        #expect(!mockHotkey.isEnabled)
    }

    @Test("Проверка исправлений аудита: AC-триггер, клампинг, уведомления, LaunchAtLogin и граница таймера")
    @MainActor
    func auditFixesRegressionTests() async throws {
        let mockBattery = MockBattery(mockInfo: BatteryInfo(percentage: 80, isCharging: true, isPluggedIn: true))
        let mockLaunch = MockLaunchAtLogin()
        let mockNotif = MockNotificationService()

        let suiteName = "com.doppio.tests.audit.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        let store = DoppioSettingsStore(defaults: defaults)
        store.customMinutes = 9999
        #expect(store.customMinutes == 720)

        let state = DoppioState(
            assertionService: MockSleepAssertion(),
            batteryMonitor: mockBattery,
            launchAtLoginService: mockLaunch,
            notificationService: mockNotif,
            smartTriggerService: MockSmartTrigger(),
            defaults: defaults
        )

        // 1. Выключение activateOnACPower деактивирует активную .acPower-сессию
        state.activateOnACPower = true
        #expect(state.isActive)
        #expect(state.activeTriggerSource == .acPower)
        state.activateOnACPower = false
        #expect(!state.isActive)
        #expect(state.lastDeactivationReason == .userDisabled)

        // 2. Клампинг batteryThreshold (5...50)
        state.batteryThreshold = 2
        #expect(state.batteryThreshold == 5)
        state.batteryThreshold = 80
        #expect(state.batteryThreshold == 50)

        // 3. Автоматический запрос прав на уведомления при первом запуске таймерной сессии (один раз)
        #expect(mockNotif.requestAuthCount == 0)
        state.activate(preset: .minutes15)
        try await Task.sleep(for: .milliseconds(30))
        #expect(mockNotif.requestAuthCount == 1)
        state.activate(preset: .minutes30)
        try await Task.sleep(for: .milliseconds(30))
        #expect(mockNotif.requestAuthCount == 1)

        // 4. Синхронизация статуса LaunchAtLogin при изменении извне
        mockLaunch.isEnabled = true
        state.refreshLaunchAtLoginStatus()
        #expect(state.isLaunchAtLogin)

        // 5. Граница SessionTimerController на 60.05 сек без уведомлений (переход на <1м)
        let controller = SessionTimerController()
        controller.showMinuteBadgeInMenuBar = true
        controller.notifyBeforeExpiry = false
        let interval = controller.nextSleepInterval(for: 60.05)
        #expect(interval < 1.0)
    }

    @Test("Регрессии аудита: защита батареи не мутирует состояние, extendSession <= 0, live customMinutes")
    @MainActor
    func secondAuditFixesRegressionTests() async {
        let mockAssertion = MockSleepAssertion()
        let mockBattery = MockBattery(mockInfo: BatteryInfo(percentage: 10, isCharging: false, isPluggedIn: false))
        let mockLaunch = MockLaunchAtLogin()

        let state = DoppioState(
            assertionService: mockAssertion,
            batteryMonitor: mockBattery,
            launchAtLoginService: mockLaunch,
            notificationService: MockNotificationService(),
            smartTriggerService: MockSmartTrigger(),
            defaults: makeTestDefaults()
        )
        state.batteryProtectionEnabled = true
        state.batteryThreshold = 20

        // 1. При низком заряде activate и activateWithTrigger не должны менять selectedPreset / activeTriggerSource
        #expect(state.selectedPreset == .indefinite)
        #expect(state.activeTriggerSource == .manual)
        state.activate(preset: .hours2)
        #expect(!state.isActive)
        #expect(state.selectedPreset == .indefinite)
        #expect(state.lastDeactivationReason == .batteryLow(percentage: 10))

        state.activateWithTrigger(.externalDisplay)
        #expect(!state.isActive)
        #expect(state.activeTriggerSource == .manual)

        // 2. Явная установка автозапуска через setLaunchAtLogin(_:)
        state.setLaunchAtLogin(true)
        #expect(state.isLaunchAtLogin)
        state.setLaunchAtLogin(true)
        #expect(state.isLaunchAtLogin)
        state.setLaunchAtLogin(false)
        #expect(!state.isLaunchAtLogin)

        // 3. Подключаем питание, запускаем .custom и проверяем extendSession с неположительным временем
        mockBattery.mockInfo = BatteryInfo(percentage: 80, isCharging: true, isPluggedIn: true)
        mockBattery.onChange?()
        state.customMinutes = 20
        state.activate(preset: .custom)
        await state.flushAssertionSync()
        let activateCallsBefore = await mockAssertion.activateCallCount

        // Изменение customMinutes обновляет длительность таймера без повторного IOKit-ассершена
        state.customMinutes = 35
        await state.flushAssertionSync()
        #expect(state.totalDurationSeconds == 35 * 60.0)
        #expect(await mockAssertion.activateCallCount == activateCallsBefore)

        // extendSession(by: 0) и extendSession(by: -60) на активной сессии игнорируются
        let totalBefore = state.totalDurationSeconds
        let remainingBefore = state.remainingSeconds ?? 0
        state.extendSession(by: 0)
        state.extendSession(by: -60)
        #expect(state.totalDurationSeconds == totalBefore)
        #expect((state.remainingSeconds ?? 0) >= remainingBefore - 1)
    }
}
