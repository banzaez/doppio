import AppKit
import Foundation
import Observation

/// Вспомогательный NSMenuItem с поддержкой замыкания на MainActor
@MainActor
private final class CallbackMenuItem: NSMenuItem {
    private var actionHandler: (@MainActor () -> Void)?

    convenience init(
        title: String,
        systemImage: String? = nil,
        keyEquivalent: String = "",
        isOn: Bool = false,
        handler: (@MainActor () -> Void)? = nil
    ) {
        self.init(title: title, action: handler != nil ? #selector(invokeHandler) : nil, keyEquivalent: keyEquivalent)
        self.target = handler != nil ? self : nil
        self.actionHandler = handler
        self.state = isOn ? .on : .off
        if let systemImage {
            self.image = NSImage(systemSymbolName: systemImage, accessibilityDescription: title)
        }
    }

    @objc private func invokeHandler() {
        actionHandler?()
    }
}

/// Нативный контроллер строки меню macOS (NSStatusItem + NSMenu) без приватных API
@MainActor
public final class StatusBarController: NSObject, NSMenuDelegate {
    private let statusItem: NSStatusItem
    private let state: DoppioState
    private let customQuickMinutes = [5, 10, 20, 45, 90, 180, 480, 720]
    private var isObserving = true

    private let activeIcon: NSImage? = {
        let baseImage = NSImage(systemSymbolName: "cup.and.saucer.fill", accessibilityDescription: "Doppio")
        let config = NSImage.SymbolConfiguration(paletteColors: [.systemOrange])
        let coloredImage = baseImage?.withSymbolConfiguration(config)
        coloredImage?.isTemplate = false
        return coloredImage
    }()

    private let inactiveIcon: NSImage? = {
        let baseImage = NSImage(systemSymbolName: "cup.and.saucer", accessibilityDescription: "Doppio")
        baseImage?.isTemplate = true
        return baseImage
    }()

    private let badgeFont = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold)

    private var lastIsActive: Bool?
    private var lastBadgeText: String?
    private var lastSubtitle: String?

    public init(state: DoppioState) {
        self.state = state
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()

        if let button = statusItem.button {
            button.target = self
            button.action = #selector(handleStatusItemClick(_:))
            button.sendAction(on: [.leftMouseDown, .rightMouseDown])
            button.imagePosition = .imageLeading
        }

        updateButton()
        observeState()
    }

    isolated deinit {
        isObserving = false
        NSStatusBar.system.removeStatusItem(statusItem)
    }

    // MARK: - Реактивное обновление кнопки в строке меню

    private func observeState() {
        guard isObserving else { return }

        withObservationTracking {
            _ = state.isActive
            _ = state.menuBarDisplayStyle
            _ = state.menuBarBadgeText
            _ = state.language
            _ = state.statusSubtitle
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.isObserving else { return }
                self.updateButton()
                self.observeState()
            }
        }
    }

    private func updateButton() {
        guard let button = statusItem.button else { return }

        if lastIsActive != state.isActive {
            lastIsActive = state.isActive
            button.image = state.isActive ? activeIcon : inactiveIcon
        }

        let newBadge: String? = (state.menuBarDisplayStyle == .standard) ? state.menuBarBadgeText : nil
        if lastBadgeText != newBadge {
            lastBadgeText = newBadge
            if let badge = newBadge {
                button.attributedTitle = NSAttributedString(
                    string: " \(badge)",
                    attributes: [.font: badgeFont]
                )
            } else {
                button.attributedTitle = NSAttributedString(string: "")
                button.title = ""
            }
        }

        let subtitle = state.statusSubtitle
        if lastSubtitle != subtitle {
            lastSubtitle = subtitle
            button.toolTip = "Doppio — \(subtitle)"
            button.setAccessibilityLabel("Doppio")
            button.setAccessibilityValue(subtitle)
        }
    }

    // MARK: - Обработка кликов (левый, правый и ⌥-клик)

    @objc private func handleStatusItemClick(_ sender: Any?) {
        let event = NSApp.currentEvent
        if state.quickToggleEnabled,
           event?.type == .leftMouseDown,
           event?.modifierFlags.contains(.option) == true {
            state.toggle()
            return
        }

        state.resyncTimerIfNeeded()
        state.refreshBatteryInfo()
        let menu = buildMenu()
        menu.delegate = self
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
    }

    public func menuDidClose(_ menu: NSMenu) {
        statusItem.menu = nil
    }

    // MARK: - Построение нативного NSMenu

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false

        appendStatusSection(to: menu)
        menu.addItem(.separator())
        appendPresetsSection(to: menu)
        menu.addItem(.separator())
        appendModeSection(to: menu)
        menu.addItem(.separator())
        appendSystemActionsSection(to: menu)

        return menu
    }

    private func appendStatusSection(to menu: NSMenu) {
        if state.isActive {
            let statusItem = CallbackMenuItem(
                title: "Doppio: \(state.statusSubtitle)",
                systemImage: "cup.and.saucer.fill"
            )
            statusItem.isEnabled = false
            menu.addItem(statusItem)

            if let triggerName = state.activeTriggerSource.badgeTitle(using: state.l10n) {
                let triggerItem = CallbackMenuItem(title: triggerName, systemImage: "bolt.fill")
                triggerItem.isEnabled = false
                menu.addItem(triggerItem)
            }

            if let info = state.batteryInfo {
                let batteryItem = CallbackMenuItem(
                    title: info.description(using: state.l10n),
                    systemImage: info.iconName
                )
                batteryItem.isEnabled = false
                menu.addItem(batteryItem)
            }

            menu.addItem(CallbackMenuItem(
                title: state.l10n.menuDeactivate,
                systemImage: "stop.circle"
            ) { [weak self] in
                self?.state.deactivate(reason: .userDisabled)
            })

            if state.remainingSeconds != nil {
                let extendItem = CallbackMenuItem(
                    title: state.l10n.menuExtend,
                    systemImage: "clock.badge.plus"
                )
                let extendSubmenu = NSMenu()
                extendSubmenu.addItem(CallbackMenuItem(title: "+15 \(state.l10n.minuteSuffix)") { [weak self] in
                    self?.state.extendSession(by: 15 * 60)
                })
                extendSubmenu.addItem(CallbackMenuItem(title: "+30 \(state.l10n.minuteSuffix)") { [weak self] in
                    self?.state.extendSession(by: 30 * 60)
                })
                extendSubmenu.addItem(CallbackMenuItem(title: "+\(state.l10n.presetHours(1))") { [weak self] in
                    self?.state.extendSession(by: 60 * 60)
                })
                extendSubmenu.addItem(.separator())
                extendSubmenu.addItem(CallbackMenuItem(title: state.l10n.menuMakeIndefinite) { [weak self] in
                    self?.state.activate(preset: .indefinite)
                })
                extendItem.submenu = extendSubmenu
                menu.addItem(extendItem)
            } else {
                menu.addItem(CallbackMenuItem(
                    title: state.l10n.presetMinutes(15),
                    systemImage: "timer"
                ) { [weak self] in
                    self?.state.activate(preset: .minutes15)
                })
            }
        } else {
            let statusItem = CallbackMenuItem(
                title: state.statusSubtitle,
                systemImage: "moon.zzz"
            )
            statusItem.isEnabled = false
            menu.addItem(statusItem)

            if let info = state.batteryInfo {
                let batteryItem = CallbackMenuItem(
                    title: info.description(using: state.l10n),
                    systemImage: info.iconName
                )
                batteryItem.isEnabled = false
                menu.addItem(batteryItem)
            }

            if let reason = state.localizedDeactivationReason {
                let reasonItem = CallbackMenuItem(title: reason, systemImage: "info.circle")
                reasonItem.isEnabled = false
                menu.addItem(reasonItem)
            }

            menu.addItem(CallbackMenuItem(
                title: "\(state.l10n.menuActivate) (\(state.selectedPreset.title(using: state.l10n)))",
                systemImage: "play.circle"
            ) { [weak self] in
                guard let self else { return }
                self.state.activate(preset: self.state.selectedPreset)
            })
        }
    }

    private func appendPresetsSection(to menu: NSMenu) {
        for preset in KeepAwakePreset.standardPresets {
            let isSelected = state.isActive && state.selectedPreset == preset
            menu.addItem(CallbackMenuItem(
                title: preset.title(using: state.l10n),
                isOn: isSelected
            ) { [weak self] in
                guard let self else { return }
                if isSelected {
                    self.state.deactivate(reason: .userDisabled)
                } else {
                    self.state.activate(preset: preset)
                }
            })
        }

        let customTitle = state.selectedPreset == .custom
            ? "\(state.l10n.presetCustom) (\(state.l10n.formattedCustomMinutes(state.customMinutes)))..."
            : "\(state.l10n.presetCustom)..."

        let customItem = CallbackMenuItem(
            title: customTitle,
            systemImage: "slider.horizontal.3"
        )
        let customSubmenu = NSMenu()
        for mins in customQuickMinutes {
            let isSelected = state.isActive && state.selectedPreset == .custom && state.customMinutes == mins
            customSubmenu.addItem(CallbackMenuItem(
                title: state.l10n.formattedCustomMinutes(mins),
                isOn: isSelected
            ) { [weak self] in
                guard let self else { return }
                if isSelected {
                    self.state.deactivate(reason: .userDisabled)
                } else {
                    self.state.activateCustom(minutes: mins)
                }
            })
        }
        customSubmenu.addItem(.separator())
        customSubmenu.addItem(CallbackMenuItem(
            title: state.l10n.customTimerExactTime,
            systemImage: "clock"
        ) { [weak self] in
            self?.promptForCustomMinutes()
        })
        customItem.submenu = customSubmenu
        menu.addItem(customItem)
    }

    private func appendModeSection(to menu: NSMenu) {
        menu.addItem(.sectionHeader(title: state.l10n.sectionMode))
        for type in SleepAssertionType.allCases {
            menu.addItem(CallbackMenuItem(
                title: type.title(using: state.l10n),
                systemImage: type.iconName,
                isOn: state.assertionType == type
            ) { [weak self] in
                self?.state.assertionType = type
            })
        }
    }

    private func appendSystemActionsSection(to menu: NSMenu) {
        menu.addItem(CallbackMenuItem(
            title: state.l10n.menuCheckUpdates,
            systemImage: "arrow.triangle.2.circlepath"
        ) { [weak self] in
            guard let self else { return }
            Task { @MainActor in
                await self.state.updateService.checkForUpdates(isUserInitiated: true)
            }
        })

        menu.addItem(CallbackMenuItem(
            title: state.l10n.settingsTitle + "...",
            systemImage: "gearshape",
            keyEquivalent: ","
        ) { [weak self] in
            guard let self else { return }
            SettingsWindowManager.shared.show(state: self.state)
        })

        menu.addItem(.separator())

        menu.addItem(CallbackMenuItem(
            title: state.l10n.quitButton,
            systemImage: "power",
            keyEquivalent: "q"
        ) { [weak self] in
            self?.state.quitApplication()
        })
    }

    // MARK: - Ввод точного времени

    private func promptForCustomMinutes() {
        let alert = NSAlert()
        alert.messageText = state.l10n.presetCustom
        alert.informativeText = state.l10n.customTimerPromptMessage
        alert.alertStyle = .informational
        alert.addButton(withTitle: state.l10n.menuActivate)
        alert.addButton(withTitle: state.l10n.cancelButton)

        let formatter = NumberFormatter()
        formatter.numberStyle = .none
        formatter.minimum = 1
        formatter.maximum = 720
        formatter.allowsFloats = false

        let input = NSTextField(frame: NSRect(x: 0, y: 0, width: 200, height: 24))
        input.formatter = formatter
        input.integerValue = state.customMinutes
        alert.accessoryView = input

        alert.layout()
        alert.window.initialFirstResponder = input

        NSApp.activate()
        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
            let text = input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if let mins = Int(text), mins >= 1 {
                state.activateCustom(minutes: mins)
            } else if input.integerValue >= 1 {
                state.activateCustom(minutes: input.integerValue)
            }
        }
    }
}
