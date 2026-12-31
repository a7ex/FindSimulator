import Foundation
import Testing
@testable import findsimulator

struct SchemeDestinationsTests {
    @Test func parsesCompatibleSectionOfCurrentXcode() {
        let output = """
        Resolved source packages:
          findsimulator: /tmp/findsimulator

        \tDestinations compatible with the "App" scheme:
        \t\t{ platform:macOS, arch:arm64, id:00008142-001145561109401C, name:My Mac }
        \t\t{ platform:DriverKit, name:Any DriverKit Host }
        \t\t{ platform:iOS Simulator, id:dvtdevice-DVTiOSDeviceSimulatorPlaceholder-iphonesimulator:placeholder, name:Any iOS Simulator Device }
        \t\t{ platform:iOS Simulator, arch:arm64, id:ios262, OS:26.2, name:iPhone 16, Pro }
        """
        #expect(SchemeDestinations.destinationIDs(in: output) == [
            "00008142-001145561109401C",
            "dvtdevice-DVTiOSDeviceSimulatorPlaceholder-iphonesimulator:placeholder",
            "ios262",
        ])
    }

    @Test func ignoresIneligibleSectionOfOlderXcode() {
        let output = """
        \tAvailable destinations for the "App" scheme:
        \t\t{ platform:iOS Simulator, id:ios264, OS:26.4, name:iPhone 17 }

        \tIneligible destinations for the "App" scheme:
        \t\t{ platform:iOS Simulator, id:ios18, OS:18.5, name:iPhone 15, error:iOS 18.5 is not installed. }
        """
        #expect(SchemeDestinations.destinationIDs(in: output) == ["ios264"])
    }

    @Test func unknownSectionYieldsNoIDs() {
        let output = """
        \tSomething new for the "App" scheme:
        \t\t{ platform:iOS Simulator, id:ios264, OS:26.4, name:iPhone 17 }
        """
        #expect(SchemeDestinations.destinationIDs(in: output).isEmpty)
    }

    @Test func buildsXcodebuildArguments() {
        let project = SchemeDestinations(project: "App.xcodeproj", workspace: nil, scheme: "App")
        #expect(project.arguments == ["xcodebuild", "-showdestinations", "-scheme", "App", "-project", "App.xcodeproj"])
        let workspace = SchemeDestinations(project: nil, workspace: "App.xcworkspace", scheme: "App")
        #expect(workspace.arguments == ["xcodebuild", "-showdestinations", "-scheme", "App", "-workspace", "App.xcworkspace"])
    }

    @Test func validatesOptionCombinations() throws {
        #expect(try findsimulator.parse(["--scheme", "App"]).scheme == "App")
        #expect(throws: (any Error).self) { try findsimulator.parse(["--project", "A.xcodeproj"]) }
        #expect(throws: (any Error).self) {
            try findsimulator.parse(["--scheme", "App", "--project", "A.xcodeproj", "--workspace", "A.xcworkspace"])
        }
    }

    @Test func latestResolvesWithinSchemeDestinations() throws {
        let versions = try makeController(major: "latest").filterSimulators()
        #expect(versions.flatMap(\.simulators).map(\.udid) == ["ios262"])
    }

    @Test func keepsOnlySchemeDestinations() throws {
        let versions = try makeController().filterSimulators()
        #expect(versions.flatMap(\.simulators).map(\.udid).sorted() == ["ios18", "ios262"])
    }

    @Test func pairsRequirePhoneInSchemeDestinations() throws {
        #expect(try makeController().filterSimulatorPairs().map(\.udid) == ["ios262"])
    }

    @Test func xcodebuildFailureIsReported() {
        #expect(throws: (any Error).self) { try makeController(failXcodebuild: true).filterSimulators() }
    }

    private func makeController(major: String = "all", failXcodebuild: Bool = false) -> SimulatorControl {
        SimulatorControl(
            osFilter: "iOS", majorVersionFilter: major, minorVersionFilter: "all",
            nameFilter: "", regexPattern: "",
            schemeDestinations: SchemeDestinations(project: "App.xcodeproj", workspace: nil, scheme: "App"),
            shell: SchemeShell(failXcodebuild: failXcodebuild)
        )
    }

    /// Supplies a fixed simulator inventory in which the scheme accepts only some devices.
    private struct SchemeShell: Shell {
        let failXcodebuild: Bool

        func execute(program: String, with arguments: [String]) -> Result<Data, Error> {
            switch arguments {
            case ["simctl", "list", "devices", "-j"]:
                return .success(Data(devices.utf8))
            case ["simctl", "list", "pairs", "-j"]:
                return .success(Data(pairs.utf8))
            case ["xcodebuild", "-showdestinations", "-scheme", "App", "-project", "App.xcodeproj"]:
                if failXcodebuild { return .failure(NSError(message: "Scheme not found")) }
                return .success(Data(destinations.utf8))
            default:
                Issue.record("Unexpected arguments: \(arguments)")
                return .failure(NSError(message: "Unexpected command"))
            }
        }

        let devices = """
        {"devices": {
          "com.apple.CoreSimulator.SimRuntime.iOS-18-5": [{"udid":"ios18","name":"iPhone 15","state":"Shutdown","isAvailable":true}],
          "com.apple.CoreSimulator.SimRuntime.iOS-26-2": [
            {"udid":"ios262","name":"iPhone 16","state":"Booted","isAvailable":true},
            {"udid":"ios262b","name":"iPhone 16e","state":"Shutdown","isAvailable":true}
          ],
          "com.apple.CoreSimulator.SimRuntime.iOS-27-2": [{"udid":"ios272","name":"iPhone 18","state":"Shutdown","isAvailable":true}]
        }}
        """

        let pairs = """
        {"pairs": {
          "accepted": {"state":"active","phone":{"udid":"ios262","name":"iPhone 16","state":"Booted"},"watch":{"udid":"w1","name":"Watch","state":"Shutdown"}},
          "rejected": {"state":"active","phone":{"udid":"ios272","name":"iPhone 18","state":"Shutdown"},"watch":{"udid":"w2","name":"Watch","state":"Shutdown"}}
        }}
        """

        // iOS 27.2 is newer than the scheme's SDK, so xcodebuild does not list it.
        let destinations = """
        \tDestinations compatible with the "App" scheme:
        \t\t{ platform:iOS Simulator, arch:arm64, id:ios18, OS:18.5, name:iPhone 15 }
        \t\t{ platform:iOS Simulator, arch:arm64, id:ios262, OS:26.2, name:iPhone 16 }
        """
    }
}
