//
//  SimulatorControl.swift
//  findsimulator
//
//  Created by Alex da Franca on 23.06.21.
//

import Foundation

/// Interface to the simctl and xcrun command-line tools.
struct SimulatorControl {
    /// The os type. It can be either 'ios', 'watchos' or 'tvos'.
    /// Note: Does only apply to filterSimulators().
    let osFilter: String

    /// The major OS version. Can be something like '12' or '14', 'all' or 'latest', which is the latest installed major version.
    /// Note: Does only apply to filterSimulators().
    let majorVersionFilter: String

    /// The minor OS version. Can be something like '2' or '4', 'all' or 'latest', which is the latest installed minor version of a given major version.
    /// Note: If 'majorOSVersion' is set to 'latest', the minor version will also be 'latest'.
    /// Only applies to filterSimulators().
    let minorVersionFilter: String

    /// A more flexible regex check on the name of the simulator.
    let regexPattern: String

    /// A simple "string.contains" check on the name of the simulator.
    let nameFilter: String

    private let currentXcode: Bool
    private let schemeDestinations: SchemeDestinations?
    private let shell: Shell
    private let decoder = JSONDecoder()

    // MARK: - Public interface

    init(
        osFilter: String,
        majorVersionFilter: String,
        minorVersionFilter: String,
        nameFilter: String,
        regexPattern: String,
        currentXcode: Bool = false,
        schemeDestinations: SchemeDestinations? = nil,
        shell: Shell = ShellCommand()
    ) {
        self.osFilter = osFilter
        self.majorVersionFilter = majorVersionFilter
        self.minorVersionFilter = minorVersionFilter
        self.nameFilter = nameFilter
        self.regexPattern = regexPattern
        self.currentXcode = currentXcode
        self.schemeDestinations = schemeDestinations
        self.shell = shell
    }

    /// Returns matching simulators grouped by runtime.
    ///
    /// - Parameter bootState: Use `"booted"` or `"shutdown"` to filter by state. The default `"all"` includes every state.
    /// - Returns: One `OsVersion` per runtime containing matching simulators, or an empty array if no simulators match.
    func filterSimulators(bootState: String = "all") throws -> [OsVersion] {
        let list = try simulatorList(pattern: nameFilter).get()
        var versions = try availableVersions(in: list, for: osFilter)
        // Restrict to the scheme before resolving 'latest', so it cannot pick a runtime the scheme rejects.
        if let ids = try schemeDestinationIDs() {
            versions = versions.restricted(to: ids)
        }
        // By default, 'latest' refers to installed versions before device filters.
        if currentXcode {
            let matches = versions.matchingDevices(regexPattern: regexPattern, bootState: bootState)
            return filterVersions(matches)
        }
        return filterVersions(versions).matchingDevices(regexPattern: regexPattern, bootState: bootState)
    }

    /// Find iPhone simulators with paired Apple Watch simulators.
    /// - Returns: Array of SimulatorInfo objects containing available iPhone simulators, which have paired AppleWatch simulators.
    func filterSimulatorPairs() throws -> [SimulatorInfo] {
        var pairs = try phonesPairedWithWatch().get().pairs.values.filter {
            $0.isAvailable && (nameFilter.isEmpty || $0.phone.name.contains(nameFilter))
        }
        if let ids = try schemeDestinationIDs() {
            pairs.removeAll { !ids.contains($0.phone.udid) }
        }
        guard currentXcode, !pairs.isEmpty else { return pairs.map(\.phone) }

        // Pair records omit OS versions. Look up both devices by UDID in the full list.
        let list = try simulatorList(pattern: "").get()
        let phones = try availableVersions(in: list, for: "ios")
        let watches = try availableVersions(in: list, for: "watchos")
        let ids = Set((phones + watches).flatMap(\.simulators).map(\.udid))
        return pairs.filter { ids.contains($0.phone.udid) && ids.contains($0.watch.udid) }.map(\.phone)
    }

    // MARK: - Private interface

    private func filterVersions(_ candidates: [OsVersion]) -> [OsVersion] {
        if majorVersionFilter.lowercased() == "latest" {
            guard let latest = candidates.max(by: { $0.version < $1.version }) else { return [] }
            return candidates.filter { $0.version == latest.version }
        }

        var versions = candidates
        if let minor = Int(minorVersionFilter),
           minor > 0 || (currentXcode && minor == 0) {
            versions.removeAll { $0.minorVersion != minor }
        }
        let major = Int(majorVersionFilter)
        if let major,
           major > 0 {
            versions.removeAll { $0.majorVersion != major }
        }

        if minorVersionFilter.lowercased() == "latest", (major ?? 0) > 0,
           let minor = versions.map(\.minorVersion).max() {
            versions.removeAll { $0.minorVersion != minor }
        }
        return versions
    }

    private func availableVersions(in list: SimulatorListResult, for platform: String) throws -> [OsVersion] {
        let limit = currentXcode ? try sdkVersion(for: platform) : nil
        return list.devices.compactMap { identifier, devices in
            let available = devices.filter { $0.isAvailable == true }
            guard !available.isEmpty,
                  let os = OsVersion(string: identifier, simulators: available),
                  os.name.lowercased() == platform.lowercased() else { return nil }
            if let limit, os.version > limit { return nil }
            return os
        }
    }

    private func sdkVersion(for platform: String) throws -> (Int, Int) {
        let sdk: String
        switch platform.lowercased() {
        case "ios": sdk = "iphonesimulator"
        case "watchos": sdk = "watchsimulator"
        case "tvos": sdk = "appletvsimulator"
        default: throw NSError(message: "Unsupported platform for --current-xcode: \(platform)")
        }

        let data = try shell.execute(program: "/usr/bin/xcrun", with: ["--sdk", sdk, "--show-sdk-version"]).get()
        let version = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = version.split(separator: ".", omittingEmptySubsequences: false)
        guard (2...3).contains(parts.count),
              let major = Int(parts[0]), major > 0,
              let minor = Int(parts[1]), minor >= 0,
              parts.count == 2 || UInt(parts[2]) != nil else {
            throw NSError(message: "Invalid SDK version for \(sdk): '\(version)'")
        }
        return (major, minor)
    }

    private func schemeDestinationIDs() throws -> Set<String>? {
        guard let schemeDestinations else { return nil }
        let data = try shell.execute(program: "/usr/bin/xcrun", with: schemeDestinations.arguments).get()
        return SchemeDestinations.destinationIDs(in: String(decoding: data, as: UTF8.self))
    }

    // MARK: - Interface to simctl command line tool

    private func simulatorList(pattern: String) -> Result<SimulatorListResult, Error> {
        var arguments = ["simctl", "list", "devices", "-j"]
        if !pattern.isEmpty {
            arguments += [pattern]
        }
        return executeJSONTask(with: arguments)
    }

    private func phonesPairedWithWatch() -> Result<PairResult, Error> {
        let arguments = ["simctl", "list", "pairs", "-j"]
        return executeJSONTask(with: arguments)
    }
    
    private func executeJSONTask<T: Decodable>(with arguments: [String]) -> Result<T, Error> {
        let rslt = shell.execute(program: "/usr/bin/xcrun", with: arguments)
        return rslt.flatMap { data in
            let rslt = Result { try decoder.decode(T.self, from: data) }
            return rslt
        }
    }
}

private extension Array where Element == OsVersion {
    func restricted(to ids: Set<String>) -> [OsVersion] {
        compactMap { os in
            let matches = os.simulators.filter { ids.contains($0.udid) }
            guard !matches.isEmpty else { return nil }
            return OsVersion(name: os.name, majorVersion: os.majorVersion, minorVersion: os.minorVersion, simulators: matches)
        }
    }

    func matchingDevices(regexPattern: String, bootState: String) -> [OsVersion] {
        let regex = regexPattern.isEmpty ? nil : try? Regex(regexPattern)
        guard regex != nil || bootState != "all" else { return self }

        return compactMap { os in
            let matches = os.simulators.filter { simulator in
                guard bootState == "all" || simulator.state.lowercased() == bootState else { return false }
                guard let regex else { return true }
                return simulator.name.contains(regex)
            }
            guard !matches.isEmpty else { return nil }
            return OsVersion(name: os.name, majorVersion: os.majorVersion, minorVersion: os.minorVersion, simulators: matches)
        }
    }
}
