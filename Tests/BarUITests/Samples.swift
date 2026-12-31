import Foundation
import QueueCore

@testable import BarUI

/// A queue in the middle of its work.
@MainActor
enum Samples {
    static let now = Date.now
    static var home: String { NSHomeDirectory() }

    static func snapshot(jobs: String, finished: String = "", cpu: Double = 84, battery: Bool = false) -> Snapshot {
        let time = now.timeIntervalSince1970
        let line = """
            {"version": 1, "time": \(time), "load": {"cpu": \(cpu), "mem": 58}, "readings": [], "on_battery": \(battery),
             "budget": {"budget": 3, "why": "up from 2: the last 10 builds stayed below 70%"},
             "limits": {"start_percent": 70, "pause_percent": 90, "budget": \(battery ? 1 : 3)},
             "jobs": [\(jobs)], "finished": [\(finished)]}
            """
        return try! Snapshot.parse(Data(line.utf8))
    }

    static func job(_ id: Int, _ state: String, _ command: String, _ dir: String, ago: Double, took: Double? = nil,
                    waiting: String = "", reason: String = "", code: Int? = nil, pauses: Int = 0, serving: Bool = false,
                    lost: Bool = false, owner: String = "", output: String = "/nonexistent") -> String {
        let begin = now.timeIntervalSince1970 - ago
        let words = command.split(separator: " ").map { "\"\($0)\"" }.joined(separator: ", ")
        return """
            {"id": \(id), "state": "\(state)", "command": [\(words)], "dir": "\(home)/work/\(dir)", "owner": "\(owner)",
             "created": \(begin), "started": \(state == "queued" ? "null" : "\(begin)"),
             "finished": \(took.map { "\(begin + $0)" } ?? "null"), "waiting": "\(waiting)", "reason": "\(reason)",
             "exit_code": \(code.map(String.init) ?? "null"), "pauses": \(pauses), "serving": \(serving),
             "output": "\(output)", "lost": \(lost)}
            """
    }

    static let active = [
        job(40, "running", "./gradlew :server:run", "shop", ago: 2900, serving: true),
        job(41, "running", "./gradlew check", "shop", ago: 192, pauses: 1),
        job(42, "paused", "./gradlew :cart:test --tests CartTest", "shop/.worktrees/cart", ago: 48,
            waiting: "paused: the computer is at 93%", pauses: 1),
        job(43, "queued", "./gradlew :cart:lint", "shop/.worktrees/cart", ago: 20,
            waiting: "job 42 is paused in this directory"),
        job(44, "queued", "./gradlew build", "library", ago: 12, waiting: "job 42 is paused and goes first"),
    ].joined(separator: ",")

    static let finished = [
        job(39, "failed", "./gradlew test", "shop", ago: 400, took: 130, reason: "exit code 1", code: 1),
        job(38, "succeeded", "./gradlew assemble", "library", ago: 700, took: 48, code: 0, pauses: 2),
        job(37, "cancelled", "./gradlew build", "shop", ago: 900, took: 75, reason: "cancelled"),
    ].joined(separator: ",")

    static func model(_ snapshot: Snapshot?, _ connection: AppModel.Connection = .live) -> AppModel {
        let model = AppModel(settings: UserDefaults(suiteName: "gradle-queue-bar-tests")!)
        if let snapshot {
            model.take(snapshot)
            model.history.add(readings, now: now, gap: 10)
        }
        model.connection = connection
        return model
    }

    /// Nine minutes, with a hole.
    static let readings: [Reading] = stride(from: -540.0, through: 0, by: 2).compactMap { (t: Double) -> Reading? in
        if t > -400 && t < -340 { return nil }
        let cpu: Double = 55 + 30 * sin(t / 70) + 9 * sin(t / 7)
        return Reading(time: now.addingTimeInterval(t), cpu: cpu, mem: 52 + 8 * sin(t / 160))
    }
}
