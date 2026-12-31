//
//  main.swift
//  findsimulator
//
//  Created by Alex da Franca on 23.06.21.
//

import Foundation
import ArgumentParser

private let marketingVersion = "0.5.0"

struct findsimulator: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Interface to simctl in order to get suitable strings for destinations for the xcodebuild command."
    )
    
    @Option(name: .shortAndLong, help: "The os type. It can be either 'ios', 'watchos' or 'tvos'. Does only apply without '--pairs' option.")
    var osType = "ios"

    @Option(name: .shortAndLong, help: "A regex pattern to match the device name. Does only apply without '--pairs' option.")
    var regexPattern = ""

    @Option(name: .shortAndLong, help: "The major OS version, 'all' or 'latest'. 'latest' selects the newest major and minor version. Ignored with --pairs.")
    var majorOSVersion = "all"

    @Option(name: .shortAndLong, help: "The minor OS version, 'all' or 'latest'. Ignored with -m latest or --pairs.")
    var subOSVersion = "all"

    @Option(name: .shortAndLong, help: "Filter by bootstate. Can be 'all', 'booted' or 'shutdown'. Defaults to 'all'.")
    var bootState = "all"

    @Flag(help: "Exclude runtimes newer than the selected Xcode's simulator SDK before resolving 'latest'. Checks both devices with --pairs.")
    var currentXcode = false

    @Option(help: "Only return simulators which are valid destinations for this scheme, as listed by 'xcodebuild -showdestinations'. Applied before resolving 'latest'.")
    var scheme: String?

    @Option(help: "The Xcode project containing --scheme. Requires --scheme.")
    var project: String?

    @Option(help: "The Xcode workspace containing --scheme. Requires --scheme.")
    var workspace: String?

    @Flag(name: .shortAndLong, help: "Find iPhone Simulator in available iPhone/Watch Pairs.")
    var pairs: Int

    @Flag(name: .shortAndLong, help: "List all available and matching simulators.")
    var listAll: Int

    @Flag(name: .shortAndLong, help: "Only return the UUID of the found simulator. Only efective if --list-all is not used.")
    var uuidOnly: Int

    @Flag(name: .shortAndLong, help: "Print version of this tool.")
    var version: Int
    
    @Argument(help: "A simple 'string contains' check on the name of the simulator. Use the [-r | --regex-pattern] option for more finegrained searches instead.")
    var nameContains = ""
    
    func validate() throws {
        if project != nil,
           workspace != nil {
            throw ValidationError("Use either --project or --workspace, not both.")
        }
        if project != nil || workspace != nil,
           scheme == nil {
            throw ValidationError("--project and --workspace require --scheme.")
        }
    }

    mutating func run() throws {
        guard version != 1 else {
            printVersion()
            return
        }
        let controller = SimulatorControl(
            osFilter: osType,
            majorVersionFilter: majorOSVersion,
            minorVersionFilter: subOSVersion,
            nameFilter: nameContains,
            regexPattern: regexPattern,
            currentXcode: currentXcode,
            schemeDestinations: scheme.map { SchemeDestinations(project: project, workspace: workspace, scheme: $0) }
        )
        if pairs == 1 {
            let sims = (try controller.filterSimulatorPairs()).sorted(by: { $0.name > $1.name})
            if listAll == 1 {
                sims.forEach {
                    print("platform=iOS Simulator,id=\($0.udid),name=\($0.name)")
                }
            } else {
                if let first = sims.first {
                    print("platform=iOS Simulator,id=\(first.udid)")
                } else {
                    throw(NSError.noDeviceFound)
                }
            }
        } else {
            let versions = try controller.filterSimulators(bootState: bootState).sorted { $0.version > $1.version }
            if listAll == 1 {
                versions.forEach { osVersion in
                    osVersion.simulators.sorted(by: { $0.name > $1.name}).forEach {
                        print("platform=\(osVersion.platform),OS=\(osVersion.versionString),id=\($0.udid),name=\($0.name)")
                    }
                }
            } else {
                var platformString = ""
                var udid = ""
                for version in versions {
                    if let first = version.simulators
                        .sorted(by: { $0.name > $1.name})
                        .first {
                        platformString = version.platform
                        udid = first.udid
                        break
                    }
                }
                if udid.isEmpty {
                    throw(NSError.noDeviceFound)
                } else {
                    if uuidOnly == 1 {
                        print(udid)
                    } else {
                        print("platform=\(platformString),id=\(udid)")
                    }
                }
            }
        }
    }

    private func printVersion() {
        print(marketingVersion)
    }
}

private extension OsVersion {
    var versionString: String {
        return "\(majorVersion).\(minorVersion)"
    }
    var platform: String {
        return "\(name) Simulator"
    }
}

private extension NSError {
    static let noDeviceFound: NSError = {
        let domain = Bundle.main.object(forInfoDictionaryKey: "CFBundleIdentifier") as? String ?? "com.farbflash"
        return NSError(domain: "\(domain).error", code: 1, userInfo: [NSLocalizedDescriptionKey: "No simulator found, which matches the query."])
    }()
}

findsimulator.main()
