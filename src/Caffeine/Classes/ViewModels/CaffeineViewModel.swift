//
//  CaffeineViewModel.swift
//  Caffeine
//
//  Created by Dominic Rodemer on 11.11.25.
//

import ApplicationServices
import Combine
import SwiftUI

/// Main view model for the Caffeine application
@MainActor
class CaffeineViewModel: ObservableObject {
    // MARK: - Published Properties

    @Published var isActive = false
    @Published var timeRemaining: TimeInterval?
    @Published var showPreferences = false

    // MARK: - Private Properties

    private var timeoutTimer: Timer?
    private var displayTimer: Timer?
    private var batteryTimer: Timer?
    private var cancellables = Set<AnyCancellable>()

    // MARK: - Initialization

    init() {
        // Explicitly ensure we start inactive
        self.isActive = false
        self.timeRemaining = nil

        self.setupObservers()

        UserDefaults.standard.register(defaults: [
            PreferenceKeys.keepDisplayOn: true,
            PreferenceKeys.lidClosed: false,
            PreferenceKeys.stopOnLowBattery: true,
        ])

        // Restore normal sleep if the app did not quit cleanly last time
        LidSleepController.setSleepDisabled(false)

        // Check if we should activate at launch
        if UserDefaults.standard.bool(forKey: PreferenceKeys.activateAtLaunch) {
            self.activate()
        }

        // Show preferences on first launch
        if !UserDefaults.standard.bool(forKey: PreferenceKeys.suppressLaunchMessage) {
            self.showPreferences = true
        }
    }

    // MARK: - Public Methods

    /// Toggles the active state
    func toggleActive() {
        if self.isActive {
            self.deactivate()
        } else {
            self.activate()
        }
    }

    /// Activates Caffeine with optional timeout
    func activate(withTimeout timeout: TimeInterval? = nil) {
        // Use default duration if no timeout specified
        let duration: TimeInterval?
        if let timeout {
            duration = timeout > 0 ? timeout : nil
        } else {
            let defaultMinutes = UserDefaults.standard.integer(forKey: PreferenceKeys.defaultDuration)
            duration = defaultMinutes > 0 ? TimeInterval(defaultMinutes * 60) : nil
        }

        if
            UserDefaults.standard.bool(forKey: PreferenceKeys.lidClosed),
            UserDefaults.standard.bool(forKey: PreferenceKeys.stopOnLowBattery),
            LidSleepController.isBatteryLow()
        {
            self.deactivate()
            self.showAlert(
                String(localized: "Battery is low", comment: "Alert title"),
                String(localized: "Lid-closed mode does not start below 20 percent battery.", comment: "Alert text")
            )
            return
        }

        // Cancel existing timers
        self.cancelTimers()

        // Set up timeout timer if duration specified
        if let duration {
            self.timeRemaining = duration

            self.timeoutTimer = Timer.scheduledTimer(
                withTimeInterval: duration,
                repeats: false
            ) { [weak self] _ in
                DispatchQueue.main.async {
                    self?.deactivate()
                }
            }

            // Update display every second
            self.displayTimer = Timer.scheduledTimer(
                withTimeInterval: 1.0,
                repeats: true
            ) { [weak self] _ in
                DispatchQueue.main.async {
                    guard
                        let self,
                        let timeoutTimer = self.timeoutTimer else
                    {
                        self?.displayTimer?.invalidate()
                        return
                    }

                    self.timeRemaining = max(0, timeoutTimer.fireDate.timeIntervalSinceNow)
                    if self.timeRemaining ?? 0 <= 0 {
                        self.displayTimer?.invalidate()
                        self.displayTimer = nil
                    }
                }
            }
        } else {
            self.timeRemaining = nil
        }

        self.isActive = true
        SleepPreventionManager.shared.preventSleep()
        self.applyLidSetting()
        self.startBatteryMonitoring()

        if UserDefaults.standard.bool(forKey: PreferenceKeys.keepAppsActive) {
            ActivitySimulator.shared.startMonitoring()
        }
    }

    /// Deactivates Caffeine
    func deactivate() {
        self.cancelTimers()
        self.timeRemaining = nil
        self.isActive = false
        SleepPreventionManager.shared.allowSleep()
        ActivitySimulator.shared.stopMonitoring()
        if !LidSleepController.setSleepDisabled(false) {
            self.showLidPermissionAlert()
        }
    }

    func setKeepDisplayOn(_ enabled: Bool) {
        UserDefaults.standard.set(enabled, forKey: PreferenceKeys.keepDisplayOn)
        if self.isActive {
            SleepPreventionManager.shared.preventSleep()
        }
    }

    func setLidClosed(_ enabled: Bool) {
        if enabled, !self.ensureLidPermission() { return }
        UserDefaults.standard.set(enabled, forKey: PreferenceKeys.lidClosed)
        if self.isActive {
            self.applyLidSetting()
        }
    }

    /// Updates activity simulation based on preference
    func updateActivitySimulation(enabled: Bool) {
        if enabled {
            // Trigger the Accessibility permission prompt by posting a no-op event
            // This prompts for "Events" permission which CGEvent.post requires
            ActivitySimulator.shared.requestPermission()
        }

        if enabled, self.isActive {
            ActivitySimulator.shared.startMonitoring()
        } else {
            ActivitySimulator.shared.stopMonitoring()
        }
    }

    /// Returns a formatted string for the remaining time
    func formattedTimeRemaining() -> String? {
        // Only return a status if actually active
        guard self.isActive else {
            return nil
        }

        // If there's time remaining, format it
        if let remaining = timeRemaining, remaining > 0 {
            let seconds = Int(remaining)

            if seconds >= 3600 {
                let hours = seconds / 3600
                let minutes = (seconds % 3600) / 60
                return String(format: "%02d:%02d", hours, minutes)
            } else if seconds > 60 {
                let minutes = seconds / 60
                let format = String(localized: "%d minutes", comment: "Time remaining in minutes")
                return String.localizedStringWithFormat(format, minutes)
            } else {
                let format = String(localized: "%d seconds", comment: "Time remaining in seconds")
                return String.localizedStringWithFormat(format, seconds)
            }
        }

        // Active with no timer (indefinite)
        return String(
            localized: "Caffeine is active",
            comment: "Status menu item shown while Caffeine is active without a time limit"
        )
    }

    // MARK: - Private Methods

    private func setupObservers() {
        // Observe workspace sleep notification
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.willSleepNotification)
            .sink { [weak self] _ in
                Task { @MainActor in
                    if UserDefaults.standard.bool(forKey: PreferenceKeys.deactivateOnManualSleep) {
                        self?.deactivate()
                    }
                }
            }
            .store(in: &self.cancellables)

        // Run-loop timers don't advance during sleep, so on wake check whether
        // the activation period elapsed and deactivate if so
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
            .sink { [weak self] _ in
                Task { @MainActor in
                    guard let self, let timeoutTimer = self.timeoutTimer else { return }
                    if timeoutTimer.fireDate.timeIntervalSinceNow <= 0 {
                        self.deactivate()
                    }
                }
            }
            .store(in: &self.cancellables)
    }

    private func applyLidSetting() {
        let enabled = UserDefaults.standard.bool(forKey: PreferenceKeys.lidClosed)
        if enabled, !self.ensureLidPermission() {
            UserDefaults.standard.set(false, forKey: PreferenceKeys.lidClosed)
            return
        }
        if !LidSleepController.setSleepDisabled(enabled) {
            UserDefaults.standard.set(false, forKey: PreferenceKeys.lidClosed)
            self.showLidPermissionAlert()
        }
    }

    /// Asks for the password the first time the lid option is used
    private func ensureLidPermission() -> Bool {
        if LidSleepController.hasPermission { return true }
        NSApp.activate(ignoringOtherApps: true)
        return LidSleepController.requestPermission(prompt: String(
            localized: "Caffeine needs your password once to control sleep with the lid closed.",
            comment: "Text of the administrator password dialog"
        ))
    }

    private func startBatteryMonitoring() {
        self.batteryTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            DispatchQueue.main.async {
                guard
                    UserDefaults.standard.bool(forKey: PreferenceKeys.lidClosed),
                    UserDefaults.standard.bool(forKey: PreferenceKeys.stopOnLowBattery),
                    LidSleepController.isBatteryLow() else { return }
                self?.deactivate()
            }
        }
    }

    private func showLidPermissionAlert() {
        self.showAlert(
            String(localized: "Cannot change lid-closed sleep", comment: "Alert title"),
            String(localized: "Turn the lid option on again to allow it.", comment: "Alert text")
        )
    }

    private func showAlert(_ title: String, _ text: String) {
        // Asynchronously, so a modal alert never blocks a state change halfway
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
            let alert = NSAlert()
            alert.messageText = title
            alert.informativeText = text
            alert.runModal()
        }
    }

    private func cancelTimers() {
        self.batteryTimer?.invalidate()
        self.batteryTimer = nil
        self.timeoutTimer?.invalidate()
        self.timeoutTimer = nil
        self.displayTimer?.invalidate()
        self.displayTimer = nil
    }
}

// MARK: - Preference Keys

enum PreferenceKeys {
    static let activateAtLaunch = "CAActivateAtLaunch"
    static let defaultDuration = "CADefaultDuration"
    static let suppressLaunchMessage = "CASuppressLaunchMessage"
    static let deactivateOnManualSleep = "CADeactivateOnManualSleep"
    static let keepAppsActive = "CAKeepAppsActive"
    static let keepDisplayOn = "CAKeepDisplayOn"
    static let lidClosed = "CALidClosed"
    static let stopOnLowBattery = "CAStopOnLowBattery"
}
