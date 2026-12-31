import Foundation

/// The load of the last minutes. The queue keeps less than one, so the app remembers.
public struct History: Equatable, Sendable {
    public static let seconds: TimeInterval = 600

    /// Readings without a hole between them.
    public struct Stretch: Equatable, Identifiable, Sendable {
        public var id: Date { readings[0].time }
        public var readings: [Reading]
    }

    public private(set) var stretches: [Stretch] = []

    public init() {}

    public var isEmpty: Bool { stretches.isEmpty }
    public var readings: [Reading] { stretches.flatMap(\.readings) }

    /// - Parameter gap: further apart, two readings are not joined: the computer slept, or nobody looked.
    public mutating func add(_ new: [Reading], now: Date, gap: TimeInterval) {
        for reading in new {
            // A `gradleq watch` that starts again brings readings that are here already.
            if let last = stretches.last?.readings.last {
                guard reading.time > last.time else { continue }
                if reading.time.timeIntervalSince(last.time) <= gap {
                    stretches[stretches.count - 1].readings.append(reading)
                    continue
                }
            }
            stretches.append(Stretch(readings: [reading]))
        }
        let start = now.addingTimeInterval(-History.seconds)
        for i in stretches.indices { stretches[i].readings.removeAll { $0.time < start || $0.time > now + 60 } }
        stretches.removeAll { $0.readings.isEmpty }
    }

    public func nearest(to time: Date) -> Reading? {
        readings.min { abs($0.time.timeIntervalSince(time)) < abs($1.time.timeIntervalSince(time)) }
    }
}
