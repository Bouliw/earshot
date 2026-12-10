import Foundation
import Testing
@testable import Earshot

/// A call app that quits mid-call (relaunched to grant a permission, updated, crashed) and comes back.
@Suite struct RejoinTests {
    @Test func theAppGetsThreeMinutesToComeBack() {
        let left = Date()
        #expect(!Recorder.gaveUp(waitingSince: left, now: left.addingTimeInterval(30)))
        #expect(!Recorder.gaveUp(waitingSince: left, now: left.addingTimeInterval(Recorder.rejoinGrace)))
        #expect(Recorder.gaveUp(waitingSince: left, now: left.addingTimeInterval(Recorder.rejoinGrace + 5)))
    }

    @Test func theTimeAwayIsFilledWithSilenceButNotTheUsualLag() {
        let minute = 16_000 * 60
        // A track always trails the clock a little: nothing to add.
        #expect(Recorder.silenceToCatchUp(written: minute, elapsed: 60.4) == 0)
        #expect(Recorder.silenceToCatchUp(written: minute, elapsed: 59) == 0)
        // Gone for 40 seconds: 40 seconds of silence.
        #expect(Recorder.silenceToCatchUp(written: minute, elapsed: 100) == 16_000 * 40)
    }

    @Test func aRawTrackCountsWhatItWrote() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "earshot-rejoin-\(UUID().uuidString).raw")
        defer { try? FileManager.default.removeItem(at: url) }
        let track = try RawTrack(url)
        track.append([Float](repeating: 0.25, count: 480))
        track.append([])
        track.append([Float](repeating: 0, count: 20))
        track.close()
        #expect(track.count == 500)
        #expect(try RawTrack.read(url).count == 500)
    }
}
