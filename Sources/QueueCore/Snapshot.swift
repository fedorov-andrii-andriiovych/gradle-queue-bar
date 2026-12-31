import Foundation

/// One line of `gradleq watch`. Its fields are described in docs/design.md of gradle-queue.
public struct Snapshot: Decodable, Equatable, Sendable {
    /// The version of the format this app understands.
    public static let version = 1

    public var version: Int
    public var time: Date
    public var load: Load?
    public var readings: [Reading]
    public var limits: Limits
    public var budget: Budget
    public var onBattery: Bool
    public var jobs: [Job]
    public var finished: [Job]

    public struct Load: Decodable, Equatable, Sendable {
        public var cpu: Double
        public var mem: Double
    }

    public struct Limits: Decodable, Equatable, Sendable {
        public var startPercent: Double
        public var pausePercent: Double
        public var budget: Int
    }

    public struct Budget: Decodable, Equatable, Sendable {
        public var budget: Int
        public var why: String
    }

    public static func parse(_ line: Data) throws -> Snapshot {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .secondsSince1970
        let version = try decoder.decode(Version.self, from: line).version
        guard version == Snapshot.version else { throw UnknownVersion(version: version) }
        return try decoder.decode(Snapshot.self, from: line)
    }

    private struct Version: Decodable {
        var version: Int
    }

    public struct UnknownVersion: Error {
        public var version: Int
    }
}

/// The load at one moment, in percent. In JSON: `[time, cpu, mem]`.
public struct Reading: Decodable, Equatable, Sendable {
    public var time: Date
    public var cpu: Double
    public var mem: Double

    public init(time: Date, cpu: Double, mem: Double) {
        self.time = time
        self.cpu = cpu
        self.mem = mem
    }

    public init(from decoder: any Decoder) throws {
        var values = try decoder.unkeyedContainer()
        time = Date(timeIntervalSince1970: try values.decode(Double.self))
        cpu = try values.decode(Double.self)
        mem = try values.decode(Double.self)
    }
}

public struct Job: Decodable, Equatable, Identifiable, Sendable {
    public enum State: String, Decodable, Sendable {
        case queued, running, paused, succeeded, failed, cancelled

        public var isFinished: Bool { self == .succeeded || self == .failed || self == .cancelled }
    }

    public var id: Int
    public var state: State
    public var command: [String]
    public var dir: String
    public var owner: String
    public var created: Date
    public var started: Date?
    public var finished: Date?
    /// Why it does not run now. Empty: it runs.
    public var waiting: String
    /// Why it ended like this. Empty for a success.
    public var reason: String
    public var exitCode: Int?
    public var pauses: Int
    /// A service whose task has started: no longer a build.
    public var serving: Bool
    /// The file with its output.
    public var output: String
    /// Its supervisor has died. The next gradleq that works with the queue closes the job.
    public var lost: Bool?

    /// How long it has been running, or waiting when it has not started.
    public func duration(at now: Date) -> TimeInterval {
        max(0, (finished ?? now).timeIntervalSince(started ?? created))
    }
}
