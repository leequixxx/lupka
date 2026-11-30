import Foundation

struct LookupStopwatch {
    private let startedAt = ContinuousClock.now

    var elapsedMilliseconds: Int64 {
        let elapsed = startedAt.duration(to: .now).components
        return elapsed.seconds * 1_000 + elapsed.attoseconds / 1_000_000_000_000_000
    }
}
