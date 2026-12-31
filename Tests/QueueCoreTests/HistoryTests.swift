import Foundation
import Testing

@testable import QueueCore

struct HistoryTests {
    private func at(_ time: Double, _ cpu: Double = 50) -> Reading {
        Reading(time: Date(timeIntervalSince1970: time), cpu: cpu, mem: 40)
    }

    private func times(_ history: History) -> [[Double]] {
        history.stretches.map { $0.readings.map(\.time.timeIntervalSince1970) }
    }

    @Test func aHoleEndsAStretch() {
        var history = History()
        history.add([at(1), at(3)], now: at(3).time, gap: 10)
        history.add([at(5), at(60), at(62)], now: at(62).time, gap: 10)
        #expect(times(history) == [[1, 3, 5], [60, 62]])
    }

    @Test func readingsThatAreHereAlreadyAreNotAddedAgain() {
        var history = History()
        history.add([at(1), at(3), at(5)], now: at(5).time, gap: 10)
        history.add([at(3), at(5), at(7)], now: at(7).time, gap: 10)
        #expect(times(history) == [[1, 3, 5, 7]])
    }

    @Test func tenMinutesAreKept() {
        var history = History()
        history.add([at(0), at(100), at(101)], now: at(101).time, gap: 10)
        history.add([at(700.5)], now: at(700.5).time, gap: 10)
        #expect(times(history) == [[101], [700.5]])
    }

    /// Else it would stand in the way of every later one.
    @Test func aReadingFromTheFutureIsDropped() {
        var history = History()
        history.add([at(9000)], now: at(10).time, gap: 10)
        history.add([at(12)], now: at(12).time, gap: 10)
        #expect(times(history) == [[12]])
    }

    @Test func theNearest() {
        var history = History()
        #expect(history.nearest(to: at(1).time) == nil)
        history.add([at(1, 10), at(3, 30), at(5, 50)], now: at(5).time, gap: 10)
        #expect(history.nearest(to: at(3.4).time)?.cpu == 30)
    }
}
