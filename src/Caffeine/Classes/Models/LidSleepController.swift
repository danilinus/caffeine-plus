//
//  LidSleepController.swift
//  Caffeine
//

import AppKit
import Foundation
import IOKit.ps

/// Switches `pmset disablesleep`, which keeps a MacBook running with the lid closed.
/// Needs a sudoers rule, which `requestPermission(prompt:)` installs once.
enum LidSleepController {
    /// Remembers that sleep was disabled by this app, so it can be restored after a crash
    private static let disabledByUsKey = "CALidSleepDisabledByUs"

    /// Returns `false` if the setting could not be changed
    @discardableResult
    static func setSleepDisabled(_ disabled: Bool) -> Bool {
        let defaults = UserDefaults.standard
        let wasDisabledByUs = defaults.bool(forKey: disabledByUsKey)

        // Never touch a sleep setting this app did not change
        if !disabled, !wasDisabledByUs { return true }

        defaults.set(true, forKey: disabledByUsKey)
        let succeeded = self.pmsetWithoutPassword(disabled)
        defaults.set(succeeded ? disabled : wasDisabledByUs, forKey: disabledByUsKey)
        return succeeded
    }

    /// `true` if the sleep setting can be switched without a password
    static var hasPermission: Bool {
        // Writing the current value back changes nothing
        let current = self.run("/usr/bin/pmset", ["-g"]).output
            .split(separator: "\n")
            .first { $0.contains("SleepDisabled") }?
            .hasSuffix("1") ?? false
        return self.pmsetWithoutPassword(current)
    }

    /// Asks for an administrator password and installs the sudoers rule.
    /// Returns `false` if the user cancelled or the rule could not be installed.
    static func requestPermission(prompt: String) -> Bool {
        var error: NSDictionary?
        NSAppleScript(source: self.permissionScript(prompt: prompt, userID: getuid()))?
            .executeAndReturnError(&error)
        return error == nil && self.hasPermission
    }

    /// The rule allows one user to run exactly the two commands used here, nothing else
    static func sudoersRule(userID: uid_t) -> String {
        "#\(userID) ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1"
    }

    static func permissionScript(prompt: String, userID: uid_t) -> String {
        // The temporary file is created and checked as root, so nobody can swap it,
        // and `visudo` rejects a broken rule before it is installed.
        // sudo skips files in sudoers.d whose names contain a dot.
        let command = [
            "f=$(/usr/bin/mktemp)",
            "/bin/echo '\(self.sudoersRule(userID: userID))' > $f",
            "/usr/sbin/visudo -cf $f",
            "/usr/bin/install -o root -g wheel -m 0440 $f /etc/sudoers.d/caffeine-\(userID)",
        ].joined(separator: " && ") + "; s=$?; /bin/rm -f $f; exit $s"

        let quotedPrompt = prompt
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")

        return "do shell script \"\(command)\" with prompt \"\(quotedPrompt)\" with administrator privileges"
    }

    private static func pmsetWithoutPassword(_ disabled: Bool) -> Bool {
        self.run("/usr/bin/sudo", ["-n", "/usr/bin/pmset", "-a", "disablesleep", disabled ? "1" : "0"]).succeeded
    }

    private static func run(_ path: String, _ arguments: [String]) -> (succeeded: Bool, output: String) {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        guard (try? process.run()) != nil else { return (false, "") }

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus == 0, String(decoding: data, as: UTF8.self))
    }

    /// `true` when running on battery with less than `threshold` percent left
    static func isBatteryLow(threshold: Int = 20) -> Bool {
        let info = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        let sources = IOPSCopyPowerSourcesList(info).takeRetainedValue() as [CFTypeRef]

        for source in sources {
            guard
                let description = IOPSGetPowerSourceDescription(info, source)?
                    .takeUnretainedValue() as? [String: Any],
                description[kIOPSPowerSourceStateKey] as? String == kIOPSBatteryPowerValue,
                let capacity = description[kIOPSCurrentCapacityKey] as? Int else { continue }

            return capacity < threshold
        }

        return false
    }
}
