import Foundation

/// "Keep only the transcript of old sessions": the sound of a session older than the delay picked in Settings
/// (Audio.m4a and the hidden tracks) and its Summary.txt go to the Trash, where they can still be put back. The
/// transcript stays, in the folder and in the Library. Sessions still waiting, cut short or that could not be
/// transcribed keep everything: their sound is needed to try again.
enum SessionCleanup {
    /// The delays offered in Settings, in days: 1 day, 2 weeks, 1 month, 3 months, 6 months, 1 year.
    static let delays = [1, 14, 30, 91, 182, 365]
    static let defaultDelay = 14
    static let files = [SessionStore.audioName, SessionStore.appTrackName, SessionStore.micTrackName, Summary.fileName]

    /// The delay picked in Settings, in days.
    static func delay(defaults: UserDefaults = .standard) -> Int {
        let days = defaults.integer(forKey: Pref.cleanUpAfter)
        return delays.contains(days) ? days : defaultDelay
    }

    /// The files of the session in `folder` to put in the Trash at `now`, once it is `days` old.
    static func due(_ record: SessionRecord, in folder: URL, after days: Int, now: Date, exists: (URL) -> Bool) -> [URL] {
        guard record.status == nil, !record.segments.isEmpty,
              exists(folder.appending(path: "Transcript.txt")),
              !exists(folder.appending(path: SessionStore.rawAudioName)),  // cut short: picked up at the next launch
              now.timeIntervalSince(record.startedAt.addingTimeInterval(record.duration)) > Double(days) * 86_400
        else { return [] }
        return files.map { folder.appending(path: $0) }.filter(exists)
    }

    /// Puts what is due in the Trash, in every sessions folder, skipping the sessions `busy` says are in use.
    /// Returns how many files went.
    @discardableResult
    static func run(bases: [URL], after days: Int, now: Date = Date(), busy: (URL) -> Bool = { _ in false },
                    remove: (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }) -> Int {
        var count = 0
        for record in SessionStore.loadAll(bases: bases) {
            guard let folder = record.folder, !busy(folder) else { continue }
            for url in due(record, in: folder, after: days, now: now, exists: { FileManager.default.fileExists(atPath: $0.path) }) {
                if (try? remove(url)) != nil { count += 1 }
            }
        }
        return count
    }
}
