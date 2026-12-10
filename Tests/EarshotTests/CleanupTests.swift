import Foundation
import Testing
@testable import Earshot

/// "Keep only the transcript of old sessions": what goes to the Trash, and what stays.
@Suite struct CleanupTests {
    /// Two weeks and a day after the sample session ended, and one day before two weeks.
    let late = sessionStart.addingTimeInterval(3727 + 15 * 86_400)
    let early = sessionStart.addingTimeInterval(3727 + 13 * 86_400)

    /// A session saved the way a recording does, with these extra files next to its transcript.
    @discardableResult
    func session(_ base: URL, _ name: String, status: SessionRecord.Status? = nil, segments: [Segment]? = nil, files: [String]) throws -> URL {
        var record = sampleRecord(segments: segments)
        record.status = status
        let folder = base.appending(path: name).appending(path: "2026-09-21")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        SessionStore.write(record, to: folder)
        for file in files { FileManager.default.createFile(atPath: folder.appending(path: file).path, contents: Data([1, 2])) }
        return folder
    }

    func contents(_ folder: URL) throws -> Set<String> { Set(try FileManager.default.contentsOfDirectory(atPath: folder.path)) }

    @Test func aSessionOverTwoWeeksOldKeepsOnlyItsTranscript() throws {
        try withTempFolder { base in
            let folder = try session(base, "Call", files: ["Audio.m4a", ".app.pcm", ".mic.pcm", "Summary.txt"])
            let count = SessionCleanup.run(bases: [base], after: 14, now: late, remove: { try FileManager.default.removeItem(at: $0) })
            #expect(count == 4)
            #expect(try contents(folder) == [".earshot.json", "Transcript.txt"])
            #expect(SessionStore.loadAll(base: base).first?.segments.count == 5)
        }
    }

    @Test func aRecentSessionKeepsEverything() throws {
        try withTempFolder { base in
            let folder = try session(base, "Call", files: ["Audio.m4a", "Summary.txt"])
            #expect(SessionCleanup.run(bases: [base], after: 14, now: early, remove: { try FileManager.default.removeItem(at: $0) }) == 0)
            #expect(try contents(folder).isSuperset(of: ["Audio.m4a", "Summary.txt"]))
        }
    }

    /// Their sound is needed to try again, or to finish the session cut short.
    @Test func sessionsWaitingFailedCutShortOrWithoutTextKeepTheirAudio() throws {
        try withTempFolder { base in
            let folders = [
                try session(base, "Waiting", status: .pending, files: ["Audio.m4a"]),
                try session(base, "Failed", status: .failed, files: ["Audio.m4a"]),
                try session(base, "Cut short", files: ["Audio.m4a", SessionStore.rawAudioName]),
                try session(base, "No text", segments: [], files: ["Audio.m4a"]),
            ]
            #expect(SessionCleanup.run(bases: [base], after: 14, now: late, remove: { try FileManager.default.removeItem(at: $0) }) == 0)
            for folder in folders { #expect(try contents(folder).contains("Audio.m4a")) }
        }
    }

    @Test func aSessionTheQueueWorksOnIsLeftAlone() throws {
        try withTempFolder { base in
            let folder = try session(base, "Call", files: ["Audio.m4a", "Summary.txt"])
            let busy = { (url: URL) in url.resolvingSymlinksInPath().path == folder.resolvingSymlinksInPath().path }
            #expect(SessionCleanup.run(bases: [base], after: 14, now: late, busy: busy, remove: { try FileManager.default.removeItem(at: $0) }) == 0)
            #expect(try contents(folder).contains("Audio.m4a"))
        }
    }

    @Test func theDelayPickedInSettingsDecides() throws {
        try withTempFolder { base in
            let folder = try session(base, "Call", files: ["Audio.m4a", "Summary.txt"])
            let twoDaysLater = sessionStart.addingTimeInterval(3727 + 2 * 86_400)
            #expect(SessionCleanup.run(bases: [base], after: 30, now: twoDaysLater, remove: { try FileManager.default.removeItem(at: $0) }) == 0)
            #expect(SessionCleanup.run(bases: [base], after: 1, now: twoDaysLater, remove: { try FileManager.default.removeItem(at: $0) }) == 2)
            #expect(try contents(folder) == [".earshot.json", "Transcript.txt"])
        }
    }

    @Test func anUnknownDelayFallsBackToTwoWeeks() throws {
        let defaults = try #require(UserDefaults(suiteName: "earshot-cleanup-\(UUID().uuidString)"))
        #expect(SessionCleanup.delay(defaults: defaults) == 14)
        defaults.set(91, forKey: Pref.cleanUpAfter)
        #expect(SessionCleanup.delay(defaults: defaults) == 91)
        defaults.set(5, forKey: Pref.cleanUpAfter)
        #expect(SessionCleanup.delay(defaults: defaults) == 14)
    }
}
