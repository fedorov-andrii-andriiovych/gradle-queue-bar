import Foundation
import Testing

@testable import QueueCore

/// A directory with a script in the place of gradleq.
final class Fake {
    let dir: String
    let gradleq: Gradleq

    init(_ script: String) throws {
        dir = NSTemporaryDirectory() + "gqb-" + UUID().uuidString
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        gradleq = Gradleq(path: dir + "/gradleq")
        try "#!/bin/sh\ncd '\(dir)'\n\(script)\n".write(toFile: gradleq.path, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: gradleq.path)
        try line.write(toFile: dir + "/line", atomically: true, encoding: .utf8)
    }

    deinit { try? FileManager.default.removeItem(atPath: dir) }

    func read(_ name: String) -> String? { try? String(contentsOfFile: dir + "/" + name, encoding: .utf8) }
}

struct ProcessTests {
    private func failure(_ script: String) async throws -> (count: Int, failure: Watch.Failure?) {
        let fake = try Fake(script)
        var count = 0
        do {
            for try await _ in Watch.snapshots(of: fake.gradleq, every: 2) { count += 1 }
            return (count, nil)
        } catch {
            return (count, error as? Watch.Failure)
        }
    }

    @Test func snapshotsArriveAndTheIntervalIsPassedOn() async throws {
        let fake = try Fake(#"echo "$@" > args; cat line; echo; cat line; echo; exec sleep 60"#)
        var count = 0
        for try await snapshot in Watch.snapshots(of: fake.gradleq, every: 5) {
            #expect(snapshot.jobs.count == 1)
            count += 1
            if count == 2 { break }
        }
        #expect(fake.read("args") == "watch --every 5\n")
    }

    @Test func theProcessEndsWithItsReader() async throws {
        let fake = try Fake("echo $$ > pid; cat line; echo; exec sleep 60")
        for try await _ in Watch.snapshots(of: fake.gradleq, every: 2) { break }
        let pid = try #require(fake.read("pid").flatMap { Int32($0.trimmingCharacters(in: .whitespacesAndNewlines)) })
        for _ in 0..<50 where kill(pid, 0) == 0 { try await Task.sleep(for: .milliseconds(100)) }
        #expect(kill(pid, 0) == -1)
    }

    @Test func whatGoesWrong() async throws {
        let old = try await failure("echo \"gradleq: error: argument COMMAND: invalid choice: 'watch' (choose from run)\" >&2; exit 2")
        #expect(old.failure == .tooOld)
        #expect(try await failure(#"echo '{"version": 2}'"#).failure == .tooNew)
        #expect(try await failure("echo one >&2; echo 'gradleq: bad config' >&2; exit 2").failure == .stopped("gradleq: bad config"))
        let died = try await failure("cat line; echo; exit 3")
        #expect(died.count == 1 && died.failure == .stopped("gradleq watch ended with code 3"))
        let gone = Gradleq(path: "/nonexistent/gradleq")
        await #expect(throws: Watch.Failure.self) { for try await _ in Watch.snapshots(of: gone, every: 2) {} }
    }

    @Test func aLotOnStderrDoesNotStopIt() async throws {
        let fake = try Fake("head -c 300000 /dev/zero | tr '\\0' 'x' >&2; cat line; echo")
        var count = 0
        _ = try? await { for try await _ in Watch.snapshots(of: fake.gradleq, every: 2) { count += 1 } }()
        #expect(count == 1)
    }

    @Test func cancelling() async throws {
        let fake = try Fake(#"echo "$@" > args"#)
        #expect(await fake.gradleq.cancel(41) == nil)
        #expect(fake.read("args") == "cancel 41\n")
        let unknown = try Fake("echo 'gradleq: there is no job 41' >&2; exit 2")
        #expect(await unknown.gradleq.cancel(41) == "gradleq: there is no job 41")
        let stubborn = try Fake("exit 1")
        #expect(await stubborn.gradleq.cancel(41) == "job 41 did not end")
        // Until here, or its directory is gone too early.
        withExtendedLifetime((fake, unknown, stubborn)) {}
    }

    @Test func whereGradleqIs() {
        let find = { (there: [String], chosen: String?) in
            Gradleq.find(chosen: chosen, home: "/me") { there.contains($0) }?.path
        }
        #expect(find(["/me/.local/bin/gradleq", "/x/gradleq"], "/x/gradleq") == "/x/gradleq")
        #expect(find(["/me/.local/bin/gradleq"], "/moved/gradleq") == "/me/.local/bin/gradleq")
        #expect(find(["/me/.local/share/gradle-queue/bin/gradleq"], nil) == "/me/.local/share/gradle-queue/bin/gradleq")
        #expect(find([], nil) == nil)
    }

    @Test func linesFromPieces() {
        var lines = Lines()
        let cut = { (text: String) in lines.add(Data(text.utf8)).map { String(decoding: $0, as: UTF8.self) } }
        #expect(cut("on") == [])
        #expect(cut("e\ntwo\n\nthr") == ["one", "two"])
        #expect(cut("ee\n") == ["three"])
    }
}

struct LogTailTests {
    private let path = NSTemporaryDirectory() + "gqb-log-" + UUID().uuidString

    private func write(_ bytes: [UInt8]) throws {
        if let file = FileHandle(forWritingAtPath: path) {
            try file.seekToEnd()
            try file.write(contentsOf: Data(bytes))
            try file.close()
        } else {
            try Data(bytes).write(to: URL(fileURLWithPath: path))
        }
    }

    @Test func itFollowsAFileThatGrows() throws {
        defer { try? FileManager.default.removeItem(atPath: path) }
        try write(Array("one\ntw".utf8))
        var log = LogTail(path: path)
        #expect(try log.read(atEnd: false) == "one\n")
        #expect(try log.read(atEnd: false) == "")
        let snowman = Array("☃".utf8)
        try write(Array("o\n".utf8) + snowman[..<1])
        #expect(try log.read(atEnd: false) == "two\n")
        try write(Array(snowman[1...]) + Array("\nend".utf8))
        #expect(try log.read(atEnd: false) == "☃\n")
        #expect(try log.read(atEnd: true) == "end")
        #expect(!log.skipped)
    }

    @Test func onlyTheEndOfALongOne() throws {
        defer { try? FileManager.default.removeItem(atPath: path) }
        try write(Array((1...100).map { "line \($0)\n" }.joined().utf8))
        var log = LogTail(path: path, limit: 25)
        #expect(try log.read(atEnd: false) == "line 99\nline 100\n")
        #expect(log.skipped)
        try write(Array("next\n".utf8))
        #expect(try log.read(atEnd: false) == "next\n")
    }

    @Test func coloursAndProgressBars() throws {
        #expect(LogTail.plain("\u{1B}[1;31mred\u{1B}[0m\r\n10%\r20%\n") == "red\n10%\n20%\n")
    }

    @Test func aLogThatWasRemoved() {
        var log = LogTail(path: path)
        #expect(throws: LogTail.Failure.self) { try log.read(atEnd: true) }
    }
}
