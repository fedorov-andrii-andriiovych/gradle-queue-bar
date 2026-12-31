import Foundation
import Testing

@testable import QueueCore

/// What `gradleq watch` prints, with one job of every kind.
let line = """
    {"version": 1, "time": 1000.5, "load": {"cpu": 84.2, "mem": 61.0}, "readings": [[998.5, 80.1, 60.9], [1000.5, 88, 61]], \
    "budget": {"budget": 2, "runs": [[61.1, false]], "why": "starting value"}, \
    "limits": {"start_percent": 70, "pause_percent": 90, "budget": 1, "settle_seconds": 20}, "on_battery": true, \
    "jobs": [{"id": 7, "state": "running", "command": ["./gradlew", "check"], "cwd": "/a/b", "dir": "/a", "service": false, \
    "serving": false, "attached": true, "limit_minutes": null, "owner": "agent-1", "created": 900.0, "started": 940.0, \
    "finished": null, "waiting": "", "reason": "", "exit_code": null, "pauses": 1, "supervisor": 5, "output": "/o/7", "lost": false}], \
    "finished": [{"id": 6, "state": "failed", "command": ["./gradlew"], "cwd": "/a", "dir": "/a", "service": false, \
    "serving": false, "attached": true, "limit_minutes": 5, "owner": "", "created": 800.0, "started": 810.0, \
    "finished": 860.0, "waiting": "", "reason": "exit code 1", "exit_code": 1, "pauses": 2, "supervisor": 4, "output": "/o/6"}]}
    """

struct SnapshotTests {
    @Test func aLineOfWatch() throws {
        let snapshot = try Snapshot.parse(Data(line.utf8))
        #expect(snapshot.load == .init(cpu: 84.2, mem: 61))
        #expect(snapshot.readings.map(\.cpu) == [80.1, 88])
        #expect(snapshot.limits == .init(startPercent: 70, pausePercent: 90, budget: 1))
        #expect(snapshot.budget == .init(budget: 2, why: "starting value"))
        #expect(snapshot.onBattery)
        let job = snapshot.jobs[0]
        #expect(job.duration(at: snapshot.time) == 60.5)
        #expect(job.owner == "agent-1" && job.output == "/o/7" && job.lost == false)
        #expect(snapshot.finished[0].exitCode == 1)
        #expect(snapshot.finished[0].duration(at: snapshot.time) == 50)
    }

    @Test func theLoadIsUnknownAtFirst() throws {
        let text = line.replacingOccurrences(of: #"{"cpu": 84.2, "mem": 61.0}"#, with: "null")
        #expect(try Snapshot.parse(Data(text.utf8)).load == nil)
    }

    @Test func anotherFormatIsNotGuessedAt() {
        #expect(throws: Snapshot.UnknownVersion.self) { try Snapshot.parse(Data(#"{"version": 2}"#.utf8)) }
    }

    @Test func texts() throws {
        #expect([0, 59.9, 60, 192, 3600, 7500].map(Text.duration) == ["0s", "59s", "1m00s", "3m12s", "1h00m", "2h05m"])
        #expect(Text.path("/Users/me/work", home: "/Users/me") == "~/work")
        #expect(Text.path("/Users/meg", home: "/Users/me") == "/Users/meg")
        var job = try Snapshot.parse(Data(line.utf8)).finished[0]
        #expect(Text.note(job) == "exit code 1, paused 2 times")
        (job.state, job.reason, job.exitCode, job.pauses) = (.succeeded, "", 0, 1)
        #expect(Text.note(job) == "exit code 0, paused once")
        (job.state, job.waiting) = (.queued, "job 7 is running in this directory")
        #expect(Text.note(job) == "job 7 is running in this directory")
        (job.state, job.serving) = (.running, true)
        #expect(Text.state(job) == "serving")
        job.lost = true
        #expect(Text.state(job) == "lost")
    }
}
