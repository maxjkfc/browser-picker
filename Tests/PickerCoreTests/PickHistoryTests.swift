import XCTest
@testable import PickerCore

final class PickHistoryTests: XCTestCase {
    private let chrome = Choice(bundleID: "chrome")
    private let safari = Choice(bundleID: "safari")
    private let work = Choice(bundleID: "chrome", profileDir: "Profile 1")

    private func picks(_ choices: [Choice]) -> [Pick] {
        choices.enumerated().map { Pick(choice: $1, at: Date(timeIntervalSince1970: Double($0))) }
    }

    private func tempFile() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathComponent("history.json")
    }

    private func at(_ seconds: Int) -> Date { Date(timeIntervalSince1970: Double(seconds)) }

    // MARK: policy

    func testThreeOfThreeLearns() {
        XCTAssertEqual(LearningPolicy().dominantChoice(in: picks([chrome, chrome, chrome])), chrome)
    }

    func testTwoOfTwoDoesNotLearn() {
        XCTAssertNil(LearningPolicy().dominantChoice(in: picks([chrome, chrome])))
    }

    func testNoPicksDoesNotLearn() {
        XCTAssertNil(LearningPolicy().dominantChoice(in: []))
    }

    func testThreeOfFourDoesNotLearn() {
        XCTAssertNil(LearningPolicy().dominantChoice(in: picks([chrome, chrome, chrome, safari])))
    }

    func testFourOfFiveLearns() {
        XCTAssertEqual(LearningPolicy().dominantChoice(in: picks([chrome, chrome, safari, chrome, chrome])), chrome)
    }

    func testTieDoesNotLearn() {
        XCTAssertNil(LearningPolicy().dominantChoice(in: picks([chrome, chrome, chrome, safari, safari, safari])))
        // Even if the share threshold were lenient, an exact tie stays undecided.
        var lenient = LearningPolicy()
        lenient.minShare = 0.5
        XCTAssertNil(lenient.dominantChoice(in: picks([chrome, chrome, chrome, safari, safari, safari])))
    }

    func testProfilesOfSameBrowserAreDistinctChoices() {
        XCTAssertNil(LearningPolicy().dominantChoice(in: picks([chrome, work, chrome, work, chrome])))
        XCTAssertEqual(LearningPolicy().dominantChoice(in: picks([work, work, work])), work)
    }

    func testOnlyWindowCounts() {
        // Ten recent picks of safari outweigh the earlier chrome habit.
        let history = picks(Array(repeating: chrome, count: 20) + Array(repeating: safari, count: 10))
        XCTAssertEqual(LearningPolicy().dominantChoice(in: history), safari)
        // Old picks that fell out of the window cannot break an otherwise clear habit.
        let recovered = picks(Array(repeating: safari, count: 5) + Array(repeating: chrome, count: 10))
        XCTAssertEqual(LearningPolicy().dominantChoice(in: recovered), chrome)
    }

    func testRecordKeepsOnlyWindowPicks() throws {
        let store = try HistoryStore(fileURL: tempFile())
        defer { try? FileManager.default.removeItem(at: store.fileURL.deletingLastPathComponent()) }
        for i in 0..<12 { try store.record(safari, for: "example.com", at: at(i)) }
        XCTAssertEqual(store.learnedHosts(), [LearnedHost(host: "example.com", choice: safari, count: 10)])
        // A changed habit takes over once it fills the window.
        for i in 12..<22 { try store.record(chrome, for: "example.com", at: at(i)) }
        XCTAssertEqual(store.learnedChoice(for: "example.com"), chrome)
        XCTAssertEqual(store.learnedHosts().first?.count, 10)
    }

    func testContradictingPickPausesLearning() throws {
        let store = try HistoryStore(fileURL: tempFile())
        defer { try? FileManager.default.removeItem(at: store.fileURL.deletingLastPathComponent()) }
        for i in 0..<3 { try store.record(chrome, for: "example.com", at: at(i)) }
        XCTAssertEqual(store.learnedChoice(for: "example.com"), chrome)
        try store.record(safari, for: "example.com", at: at(3))
        XCTAssertNil(store.learnedChoice(for: "example.com"))
        XCTAssertTrue(store.learnedHosts().isEmpty)
        XCTAssertEqual(store.hostCount, 1)
    }

    // MARK: host cap

    func testHostCapDropsLeastRecentlyPickedHost() throws {
        var policy = LearningPolicy()
        policy.maxHosts = 2
        let store = try HistoryStore(fileURL: tempFile(), policy: policy)
        defer { try? FileManager.default.removeItem(at: store.fileURL.deletingLastPathComponent()) }
        try store.record(chrome, for: "a.com", at: at(1))
        try store.record(chrome, for: "b.com", at: at(2))
        try store.record(chrome, for: "a.com", at: at(3))  // a.com is now fresher than b.com
        try store.record(chrome, for: "c.com", at: at(4))
        XCTAssertEqual(store.hostCount, 2)
        // b.com was dropped, so a.com and c.com keep their picks.
        for _ in 0..<2 { try store.record(chrome, for: "a.com", at: at(5)) }
        for _ in 0..<2 { try store.record(chrome, for: "c.com", at: at(6)) }
        XCTAssertEqual(Set(store.learnedHosts().map(\.host)), ["a.com", "c.com"])
        XCTAssertEqual(try HistoryStore(fileURL: store.fileURL, policy: policy).hostCount, 2)
    }

    // MARK: persistence

    func testMissingFileIsEmptyHistory() throws {
        let store = try HistoryStore(fileURL: tempFile())
        XCTAssertEqual(store.hostCount, 0)
        XCTAssertNil(store.learnedChoice(for: "example.com"))
        XCTAssertTrue(store.learnedHosts().isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.fileURL.path))
    }

    func testPicksSurviveReload() throws {
        let file = tempFile()
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let store = try HistoryStore(fileURL: file)
        for i in 0..<3 { try store.record(work, for: "example.com", at: at(i)) }
        try store.record(chrome, for: "once.com", at: at(10))

        let reloaded = try HistoryStore(fileURL: file)
        XCTAssertEqual(reloaded.learnedChoice(for: "example.com"), work)
        XCTAssertNil(reloaded.learnedChoice(for: "once.com"))
        XCTAssertEqual(reloaded.hostCount, 2)
        XCTAssertEqual(reloaded.learnedHosts(), [LearnedHost(host: "example.com", choice: work, count: 3)])
        // Reloaded picks keep counting toward the same habit.
        try reloaded.record(work, for: "example.com", at: at(20))
        XCTAssertEqual(try HistoryStore(fileURL: file).learnedHosts().first?.count, 4)
    }

    func testHistoryStoresHostsOnly() throws {
        let file = tempFile()
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        try HistoryStore(fileURL: file).record(chrome, for: "example.com", at: at(1))
        let text = try String(contentsOf: file, encoding: .utf8)
        XCTAssertTrue(text.contains("example.com"))
        XCTAssertFalse(text.contains("http"))
    }

    func testCorruptFileThrowsAndIsLeftUntouched() throws {
        let file = tempFile()
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let garbage = Data("{ not json".utf8)
        try garbage.write(to: file)
        XCTAssertThrowsError(try HistoryStore(fileURL: file))
        XCTAssertEqual(try Data(contentsOf: file), garbage)
    }

    func testWrongShapeFileThrows() throws {
        let file = tempFile()
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        try Data("[1, 2, 3]".utf8).write(to: file)
        XCTAssertThrowsError(try HistoryStore(fileURL: file))
    }

    func testFailedWriteLeavesMemoryUnchanged() throws {
        // The parent "directory" is a regular file, so the write cannot succeed.
        let blocker = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data().write(to: blocker)
        defer { try? FileManager.default.removeItem(at: blocker) }
        let store = try HistoryStore(fileURL: blocker.appendingPathComponent("history.json"))
        XCTAssertThrowsError(try store.record(chrome, for: "example.com", at: at(1)))
        XCTAssertEqual(store.hostCount, 0)
    }

    // MARK: forget / clear

    func testForgetRemovesOnlyThatHostAndPersists() throws {
        let file = tempFile()
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let store = try HistoryStore(fileURL: file)
        for i in 0..<3 {
            try store.record(chrome, for: "a.com", at: at(i))
            try store.record(safari, for: "b.com", at: at(i))
        }
        try store.forget(host: "a.com")
        XCTAssertNil(store.learnedChoice(for: "a.com"))
        XCTAssertEqual(store.learnedChoice(for: "b.com"), safari)
        XCTAssertEqual(store.hostCount, 1)

        let reloaded = try HistoryStore(fileURL: file)
        XCTAssertNil(reloaded.learnedChoice(for: "a.com"))
        XCTAssertEqual(reloaded.learnedChoice(for: "b.com"), safari)
    }

    func testForgottenHostRelearnsFromScratch() throws {
        let store = try HistoryStore(fileURL: tempFile())
        defer { try? FileManager.default.removeItem(at: store.fileURL.deletingLastPathComponent()) }
        for i in 0..<3 { try store.record(chrome, for: "a.com", at: at(i)) }
        try store.forget(host: "a.com")
        for i in 3..<5 { try store.record(chrome, for: "a.com", at: at(i)) }
        XCTAssertNil(store.learnedChoice(for: "a.com"), "old picks must not count after forgetting")
    }

    func testForgetUnknownHostIsHarmless() throws {
        let store = try HistoryStore(fileURL: tempFile())
        defer { try? FileManager.default.removeItem(at: store.fileURL.deletingLastPathComponent()) }
        try store.record(chrome, for: "a.com", at: at(1))
        try store.forget(host: "nope.com")
        XCTAssertEqual(store.hostCount, 1)
    }

    func testClearRemovesEverythingAndPersists() throws {
        let file = tempFile()
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let store = try HistoryStore(fileURL: file)
        for i in 0..<3 {
            try store.record(chrome, for: "a.com", at: at(i))
            try store.record(safari, for: "b.com", at: at(i))
        }
        try store.clear()
        XCTAssertEqual(store.hostCount, 0)
        XCTAssertTrue(store.learnedHosts().isEmpty)
        XCTAssertEqual(try HistoryStore(fileURL: file).hostCount, 0)
    }

    func testLearnedHostsOrderedByCountThenHost() throws {
        let store = try HistoryStore(fileURL: tempFile())
        defer { try? FileManager.default.removeItem(at: store.fileURL.deletingLastPathComponent()) }
        for i in 0..<3 {
            try store.record(chrome, for: "b.com", at: at(i))
            try store.record(chrome, for: "a.com", at: at(i))
        }
        for i in 3..<6 { try store.record(chrome, for: "z.com", at: at(i)) }
        for i in 3..<6 { try store.record(chrome, for: "z.com", at: at(i)) }
        XCTAssertEqual(store.learnedHosts().map(\.host), ["z.com", "a.com", "b.com"])
    }

    // MARK: settings

    func testLearningDefaultsToOn() throws {
        XCTAssertTrue(Settings().learning)
        // Settings files written before learning existed, or hand-edited, stay valid.
        let legacy = try JSONDecoder().decode(
            Settings.self, from: Data(#"{"rules":{"example.com":{"bundleID":"chrome"}},"hidden":["x"]}"#.utf8))
        XCTAssertTrue(legacy.learning)
        XCTAssertEqual(legacy.rules["example.com"], chrome)
        XCTAssertEqual(legacy.hidden, ["x"])
        XCTAssertTrue(try JSONDecoder().decode(Settings.self, from: Data("{}".utf8)).learning)
    }

    func testLearningOffPersistsAlongsideOtherSettings() throws {
        let file = tempFile()
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let store = try SettingsStore(fileURL: file)
        try store.update {
            $0.rules = ["example.com": self.chrome]
            $0.hidden = ["x"]
            $0.learning = false
        }
        let reloaded = try SettingsStore(fileURL: file).settings
        XCTAssertFalse(reloaded.learning)
        XCTAssertEqual(reloaded.rules, ["example.com": chrome])
        XCTAssertEqual(reloaded.hidden, ["x"])
        // Toggling learning must not disturb rules or hidden apps.
        try store.update { $0.learning = true }
        let toggled = try SettingsStore(fileURL: file).settings
        XCTAssertTrue(toggled.learning)
        XCTAssertEqual(toggled.rules, ["example.com": chrome])
        XCTAssertEqual(toggled.hidden, ["x"])
    }
}
