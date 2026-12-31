import Foundation
import QueueCore
import Testing

@testable import BarUI

/// The model with a script in the place of gradleq.
@MainActor
final class ModelTests {
    private let dir = NSTemporaryDirectory() + "gqb-model-" + UUID().uuidString
    private let settings: UserDefaults
    private let suite = "gqb-" + UUID().uuidString
    private var models: [AppModel] = []

    init() throws {
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        settings = UserDefaults(suiteName: suite)!
        settings.set(dir + "/gradleq", forKey: "gradleq")
    }

    deinit {
        UserDefaults.standard.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(atPath: dir)
    }

    private func script(_ text: String) throws {
        let path = dir + "/gradleq"
        try "#!/bin/sh\ncd '\(dir)'\n\(text)\n".write(toFile: path, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)
    }

    private func start() -> AppModel {
        let model = AppModel(settings: settings)
        model.start()
        return model
    }

    private func until(_ what: String, _ check: () -> Bool) async throws {
        for _ in 0..<200 {
            if check() { return }
            try await Task.sleep(for: .milliseconds(50))
        }
        Issue.record("timed out waiting for: \(what)")
    }

    private func line(_ id: Int) -> String {
        """
        {"version":1,"time":\(Date.now.timeIntervalSince1970),"load":null,"readings":[[\(Date.now.timeIntervalSince1970),50,40]],\
        "budget":{"budget":2,"why":"starting value"},"limits":{"start_percent":70,"pause_percent":90,"budget":2},"on_battery":false,\
        "jobs":[{"id":\(id),"state":"running","command":["x"],"dir":"/a","owner":"","created":1,"started":1,"finished":null,\
        "waiting":"","reason":"","exit_code":null,"pauses":0,"serving":false,"output":"/o","lost":false}],"finished":[]}
        """
    }

    @Test func itShowsTheQueueAndTakesAnotherInterval() async throws {
        try script("echo $3 >> asked; echo '\(line(7))'; exec sleep 60")
        let model = start()
        defer { model.stop() }
        try await until("a snapshot") { model.snapshot != nil }
        #expect(model.connection == .live && model.job(7) != nil && !model.history.isEmpty)
        model.interval = 10
        try await until("another watch") { (try? String(contentsOfFile: dir + "/asked", encoding: .utf8)) == "2\n10\n" }
        #expect(AppModel(settings: settings).interval == 10)
    }

    @Test func itComesBackAfterTrouble() async throws {
        try script("echo 'gradleq: broken' >&2; exit 2")
        let model = start()
        defer { model.stop() }
        try await until("the failure") { model.connection == .failed("gradleq: broken") }
        try script("echo '\(line(8))'; exec sleep 60")
        try await until("a snapshot") { model.connection == .live && model.job(8) != nil }
    }

    @Test func cancelling() async throws {
        try script("[ $1 = cancel ] && { echo \"$2\" >> cancelled; sleep 0.3; echo nope >&2; exit 1; }; echo '\(line(7))'; exec sleep 60")
        let model = start()
        defer { model.stop() }
        try await until("a snapshot") { model.snapshot != nil }
        model.cancel(7)
        model.cancel(7)
        #expect(model.cancelling == [7])
        try await until("the answer") { model.cancelling.isEmpty }
        #expect(model.cancelErrors == [7: "nope"])
        #expect(try String(contentsOfFile: dir + "/cancelled", encoding: .utf8) == "7\n")
    }

    @Test func aStrangeIntervalInTheSettings() {
        settings.set(-3, forKey: "interval")
        #expect(AppModel(settings: settings).interval == 2)
    }
}
