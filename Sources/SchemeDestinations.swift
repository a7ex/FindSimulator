//
//  SchemeDestinations.swift
//  findsimulator
//

import Foundation

/// The Xcode project or workspace and scheme whose run destinations restrict the found simulators.
struct SchemeDestinations: Equatable {
    /// The path to an `.xcodeproj`, or `nil` to let xcodebuild pick one in the current directory.
    let project: String?

    /// The path to an `.xcworkspace`, or `nil` when using a project or the current directory.
    let workspace: String?

    /// The scheme whose compatible destinations are queried.
    let scheme: String

    /// The arguments for `xcrun` that list the destinations of the scheme.
    var arguments: [String] {
        var arguments = ["xcodebuild", "-showdestinations", "-scheme", scheme]
        if let project {
            arguments += ["-project", project]
        }
        if let workspace {
            arguments += ["-workspace", workspace]
        }
        return arguments
    }

    /// Extracts the device identifiers listed as usable destinations in `xcodebuild -showdestinations` output.
    ///
    /// Only sections headed "Destinations compatible with" (current Xcode) or "Available destinations"
    /// (older Xcode) count. Entries under any other heading, such as "Ineligible destinations", are ignored.
    ///
    /// - Parameter output: The standard output of `xcodebuild -showdestinations`.
    /// - Returns: The `id` values of all usable destinations, including placeholder identifiers,
    ///   or an empty set if no usable section is found.
    static func destinationIDs(in output: String) -> Set<String> {
        var ids = Set<String>()
        var isUsableSection = false
        for line in output.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("{"), trimmed.hasSuffix("}") else {
                if trimmed.hasSuffix("scheme:") {
                    isUsableSection = trimmed.hasPrefix("Destinations compatible with")
                        || trimmed.hasPrefix("Available destinations")
                }
                continue
            }
            guard isUsableSection else { continue }
            // Entries look like `{ platform:iOS Simulator, arch:arm64, id:<UDID>, OS:26.2, name:iPhone 17 }`.
            let fields = trimmed.dropFirst().dropLast().split(separator: ",")
            for field in fields {
                let pair = field.split(separator: ":", maxSplits: 1)
                if pair.count == 2, pair[0].trimmingCharacters(in: .whitespaces) == "id" {
                    ids.insert(pair[1].trimmingCharacters(in: .whitespaces))
                }
            }
        }
        return ids
    }
}
