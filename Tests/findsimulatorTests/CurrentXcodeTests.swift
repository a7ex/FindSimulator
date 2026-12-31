import XCTest
@testable import findsimulator

/// Exercises SDK limits on a CI host with runtimes from multiple Xcode versions.
final class CurrentXcodeTests: XCTestCase {
    func testFlagIsOptIn() throws {
        XCTAssertFalse(try findsimulator.parse([]).currentXcode)
        XCTAssertTrue(try findsimulator.parse(["--current-xcode"]).currentXcode)
        let controller = makeController(currentXcode: false, major: "latest", sdk: nil)
        XCTAssertEqual(try controller.filterSimulators().map(\.majorVersion), [27])
    }

    func testExcludesNewerMajorAndMinorButKeepsOlderRuntimes() throws {
        let versions = try makeController().filterSimulators()
        XCTAssertEqual(versions.flatMap(\.simulators).map(\.udid).sorted(), ["ios18", "ios260", "ios262", "ios264"])
    }

    func testAppliesSDKLimitBeforeLatest() throws {
        let controller = makeController(major: "latest", sdk: "26.4.1\n")
        XCTAssertEqual(try controller.filterSimulators().flatMap(\.simulators).map(\.udid), ["ios264"])
    }

    func testLatestFallsBackWhenSDKRuntimeIsMissing() throws {
        let controller = makeController(major: "26", minor: "latest", sdk: "26.3")
        XCTAssertEqual(try controller.filterSimulators().map(\.minorVersion), [2])
    }

    func testLatestConsidersMatchingDevices() throws {
        let controller = makeController(major: "latest", minor: "latest", regex: "^iPhone 16$")
        XCTAssertEqual(try controller.filterSimulators().map(\.minorVersion), [2])
    }

    func testLatestConsidersBootState() throws {
        let controller = makeController(major: "latest", minor: "latest")
        XCTAssertEqual(try controller.filterSimulators(bootState: "booted").map(\.minorVersion), [2])
    }

    func testLatestMajorIgnoresExplicitMinor() throws {
        let controller = makeController(major: "latest", minor: "5")
        XCTAssertEqual(try controller.filterSimulators().flatMap(\.simulators).map(\.udid), ["ios264"])

        let unrestricted = makeController(currentXcode: false, major: "latest", minor: "5")
        XCTAssertEqual(try unrestricted.filterSimulators().flatMap(\.simulators).map(\.udid), ["ios272"])
    }

    func testExplicitFiltersCannotBypassSDKLimit() throws {
        XCTAssertTrue(try makeController(major: "27").filterSimulators().isEmpty)
        XCTAssertTrue(try makeController(major: "26", minor: "5").filterSimulators().isEmpty)
        XCTAssertTrue(try makeController(sdk: "17.0").filterSimulators().isEmpty)
    }

    func testZeroMinorAndNumericComparison() throws {
        XCTAssertEqual(try makeController(major: "26", sdk: "26.0").filterSimulators().map(\.minorVersion), [0])
        XCTAssertEqual(try makeController(major: "26", minor: "0").filterSimulators().map(\.minorVersion), [0])
        let controller = makeController(major: "26", minor: "latest", sdk: "26.10")
        XCTAssertEqual(try controller.filterSimulators().map(\.minorVersion), [10])
    }

    func testUsesPlatformSpecificSDK() throws {
        XCTAssertEqual(try makeController(os: "watchOS").filterSimulators().map(\.minorVersion), [2])
        XCTAssertEqual(try makeController(os: "tvOS").filterSimulators().map(\.minorVersion), [1])
    }

    func testPairsRequireBothDevicesWithinTheirSDKLimits() throws {
        let phones = try makeController().filterSimulatorPairs()
        XCTAssertEqual(phones.map(\.udid), ["ios264"])
    }

    func testSDKLookupFailsClosed() {
        XCTAssertThrowsError(try makeController(sdk: nil).filterSimulators()) { error in
            XCTAssertEqual(error.localizedDescription, "Missing SDK")
        }
        for version in ["", "26.x", "26.4beta", "26..4"] {
            XCTAssertThrowsError(try makeController(sdk: version).filterSimulators()) { error in
                XCTAssertTrue(error.localizedDescription.contains("iphonesimulator"))
            }
        }
        XCTAssertThrowsError(try makeController(os: "unknown").filterSimulators())
    }

    private func makeController(
        currentXcode: Bool = true, os: String = "iOS", major: String = "all", minor: String = "all",
        regex: String = "", sdk: String? = "26.4"
    ) -> SimulatorControl {
        SimulatorControl(
            osFilter: os, majorVersionFilter: major, minorVersionFilter: minor,
            nameFilter: "", regexPattern: regex, currentXcode: currentXcode, shell: XcodeShell(iosSDK: sdk)
        )
    }

    /// Supplies a fixed simulator inventory and independent SDK versions for each platform.
    private struct XcodeShell: Shell {
        let iosSDK: String?

        func execute(program: String, with arguments: [String]) -> Result<Data, Error> {
            XCTAssertEqual(program, "/usr/bin/xcrun")
            switch arguments {
            case ["--sdk", "iphonesimulator", "--show-sdk-version"]:
                guard let iosSDK else { return .failure(NSError(message: "Missing SDK")) }
                return .success(Data(iosSDK.utf8))
            case ["--sdk", "watchsimulator", "--show-sdk-version"]:
                return .success(Data("26.2".utf8))
            case ["--sdk", "appletvsimulator", "--show-sdk-version"]:
                return .success(Data("26.1".utf8))
            case ["simctl", "list", "devices", "-j"]:
                return .success(Data(devices.utf8))
            case ["simctl", "list", "pairs", "-j"]:
                return .success(Data(pairs.utf8))
            default:
                XCTFail("Unexpected xcrun arguments: \(arguments)")
                return .failure(NSError(message: "Unexpected command"))
            }
        }

        let devices = """
        {"devices": {
          "com.apple.CoreSimulator.SimRuntime.iOS-18-5": [{"udid":"ios18","name":"iPhone 15","state":"Shutdown","isAvailable":true}],
          "com.apple.CoreSimulator.SimRuntime.iOS-26-0": [{"udid":"ios260","name":"iPhone 16","state":"Shutdown","isAvailable":true}],
          "com.apple.CoreSimulator.SimRuntime.iOS-26-2": [{"udid":"ios262","name":"iPhone 16","state":"Booted","isAvailable":true}],
          "com.apple.CoreSimulator.SimRuntime.iOS-26-4": [
            {"udid":"ios264","name":"iPhone 17","state":"Shutdown","isAvailable":true},
            {"udid":"unavailable","name":"iPhone 16","state":"Shutdown","isAvailable":false}
          ],
          "com.apple.CoreSimulator.SimRuntime.iOS-26-5": [{"udid":"ios265","name":"iPhone 17","state":"Shutdown","isAvailable":true}],
          "com.apple.CoreSimulator.SimRuntime.iOS-26-10": [{"udid":"ios2610","name":"iPhone 17","state":"Shutdown","isAvailable":true}],
          "com.apple.CoreSimulator.SimRuntime.iOS-27-2": [{"udid":"ios272","name":"iPhone 18","state":"Shutdown","isAvailable":true}],
          "com.apple.CoreSimulator.SimRuntime.watchOS-26-2": [{"udid":"w2","name":"Watch","state":"Shutdown","isAvailable":true}],
          "com.apple.CoreSimulator.SimRuntime.watchOS-26-3": [{"udid":"w3","name":"Watch","state":"Shutdown","isAvailable":true}],
          "com.apple.CoreSimulator.SimRuntime.tvOS-26-1": [{"udid":"tv1","name":"TV","state":"Shutdown","isAvailable":true}],
          "com.apple.CoreSimulator.SimRuntime.tvOS-26-2": [{"udid":"tv2","name":"TV","state":"Shutdown","isAvailable":true}]
        }}
        """

        let pairs = """
        {"pairs": {
          "valid": {"state":"active","phone":{"udid":"ios264","name":"iPhone 17","state":"Shutdown"},"watch":{"udid":"w2","name":"Watch","state":"Shutdown"}},
          "newWatch": {"state":"active","phone":{"udid":"ios262","name":"iPhone 16","state":"Booted"},"watch":{"udid":"w3","name":"Watch","state":"Shutdown"}},
          "newPhone": {"state":"active","phone":{"udid":"ios272","name":"iPhone 18","state":"Shutdown"},"watch":{"udid":"w2","name":"Watch","state":"Shutdown"}}
        }}
        """
    }
}
