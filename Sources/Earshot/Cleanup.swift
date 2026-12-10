import Foundation

/// "Keep only the transcript after two weeks": the sound of an old session (Audio.m4a and the hidden tracks) and its
/// Summary.txt go to the Trash, where they can still be put back. The transcript stays, in the folder and in the
/// Library. Sessions still waiting, cut short or that could not be transcribed keep everything: their sound is
/// needed to try again.
enum SessionCleanup {
    static let age: TimeInterval = 14 * 24 * 3600
    static let files = [SessionStore.audioName, SessionStore.appTrackName, SessionStore.micTrackName, Summary.fileName]

    /// The files of the session in `folder` to put in the Trash at `now`.
    static func due(_ record: SessionRecord, in folder: URL, now: Date, exists: (URL) -> Bool) -> [URL] {
        guard record.status == nil, !record.segments.isEmpty,
              exists(folder.appending(path: "Transcript.txt")),
              !exists(folder.appending(path: SessionStore.rawAudioName)),  // cut short: picked up at the next launch
              now.timeIntervalSince(record.startedAt.addingTimeInterval(record.duration)) > age
        else { return [] }
        return files.map { folder.appending(path: $0) }.filter(exists)
    }

    /// Puts what is due in the Trash, in every sessions folder, skipping the sessions `busy` says are in use.
    /// Returns how many files went.
    @discardableResult
    static func run(bases: [URL], now: Date = Date(), busy: (URL) -> Bool = { _ in false },
                    remove: (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }) -> Int {
        var count = 0
        for record in SessionStore.loadAll(bases: bases) {
            guard let folder = record.folder, !busy(folder) else { continue }
            for url in due(record, in: folder, now: now, exists: { FileManager.default.fileExists(atPath: $0.path) }) {
                if (try? remove(url)) != nil { count += 1 }
            }
        }
        return count
    }
}
