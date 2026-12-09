import XCTest
@testable import PickerCore

final class PickerCoreTests: XCTestCase {
    func testHostKeyNormalises() {
        XCTAssertEqual(HostKey.key(for: URL(string: "https://WWW.Example.com./a?b=1")!), "example.com")
        XCTAssertEqual(HostKey.key(for: URL(string: "http://sub.example.com:8080/")!), "sub.example.com")
    }

    func testHostKeyRejectsNonWebURLs() {
        XCTAssertNil(HostKey.key(for: URL(string: "file:///tmp/a.html")!))
        XCTAssertNil(HostKey.key(for: URL(string: "mailto:a@b.c")!))
    }

    func testNormalizePattern() {
        XCTAssertEqual(HostKey.normalize(pattern: "  WWW.GitHub.com "), "github.com")
        XCTAssertEqual(HostKey.normalize(pattern: "https://Gist.GitHub.com/x?y=1"), "gist.github.com")
        XCTAssertEqual(HostKey.normalize(pattern: "*.GitHub.com"), "*.github.com")
        XCTAssertNil(HostKey.normalize(pattern: ""))
        XCTAssertNil(HostKey.normalize(pattern: "git hub.com"))
        XCTAssertNil(HostKey.normalize(pattern: "a/b"))
    }

    func testWildcardRulesPreferExactThenMostSpecific() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        let store = try SettingsStore(fileURL: file)
        let chrome = Choice(bundleID: "chrome"), brave = Choice(bundleID: "brave"), safari = Choice(bundleID: "safari")
        try store.update { $0.rules = ["*.example.com": chrome, "*.a.example.com": brave, "x.a.example.com": safari] }

        XCTAssertEqual(store.choice(for: "x.a.example.com"), safari)
        XCTAssertEqual(store.choice(for: "y.a.example.com"), brave)
        XCTAssertEqual(store.choice(for: "b.example.com"), chrome)
        XCTAssertNil(store.choice(for: "example.com"), "a wildcard does not match the bare domain")
        XCTAssertNil(store.choice(for: "notexample.com"))
    }

    func testProfilesParseOrdersDefaultFirstThenNatural() throws {
        let json = """
        {"profile":{"info_cache":{
          "Profile 10":{"name":"C"},"Profile 2":{"name":"B"},"Default":{"name":"A"},"Profile 3":{}
        }}}
        """
        let profiles = try ChromiumProfiles.parse(localState: Data(json.utf8))
        XCTAssertEqual(profiles.map(\.dir), ["Default", "Profile 2", "Profile 3", "Profile 10"])
        XCTAssertEqual(profiles[3].name, "C")
        XCTAssertEqual(profiles[2].name, "Profile 3", "missing name falls back to the directory")
    }

    func testProfilesOfNonChromiumOrNeverRunBrowserAreEmpty() throws {
        let tmp = FileManager.default.temporaryDirectory
        XCTAssertEqual(try ChromiumProfiles.profiles(bundleID: "com.apple.Safari", appSupport: tmp), [])
        XCTAssertEqual(try ChromiumProfiles.profiles(bundleID: "com.google.Chrome", appSupport: tmp), [])
    }

    func testStoreRoundTripAndCorruptFileThrows() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("nested/settings.json")

        let store = try SettingsStore(fileURL: file)
        XCTAssertNil(store.choice(for: "example.com"))
        let choice = Choice(bundleID: "com.google.Chrome", profileDir: "Profile 2")
        try store.remember(choice, for: "example.com")

        XCTAssertEqual(try SettingsStore(fileURL: file).choice(for: "example.com"), choice)

        try Data("{ not json".utf8).write(to: file)
        XCTAssertThrowsError(try SettingsStore(fileURL: file))
    }

    func testStoreAcceptsHandWrittenFileWithOnlyHidden() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        try Data(#"{"hidden":["com.apple.dt.Xcode"]}"#.utf8).write(to: file)
        let store = try SettingsStore(fileURL: file)
        XCTAssertEqual(store.settings.hidden, ["com.apple.dt.Xcode"])
        XCTAssertTrue(store.settings.rules.isEmpty)
    }
}
