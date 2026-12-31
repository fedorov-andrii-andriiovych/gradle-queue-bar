import Foundation

/// `gradleq watch` as a stream of snapshots.
public enum Watch {
    public enum Failure: Error, Equatable, Sendable {
        /// This gradleq has no `watch`.
        case tooOld
        /// It prints a format that this app does not know.
        case tooNew
        case stopped(String)
    }

    /// Ends only with a `Failure`, or when the task that reads it is cancelled; the process ends with it.
    public static func snapshots(of gradleq: Gradleq, every seconds: Int) -> AsyncThrowingStream<Snapshot, any Error> {
        AsyncThrowingStream(bufferingPolicy: .bufferingNewest(4)) { stream in
            let process = gradleq.process(["watch", "--every", String(seconds)])
            let output = Pipe(), errors = Pipe()
            process.standardOutput = output
            process.standardError = errors
            do {
                try process.run()
            } catch {
                stream.finish(throwing: Failure.stopped(error.localizedDescription))
                return
            }
            stream.onTermination = { _ in process.terminate() }
            // Read all the time: a full pipe would stop the process.
            let said = Tail()
            let allSaid = DispatchSemaphore(value: 0)
            Thread {
                while case let data = errors.fileHandleForReading.availableData, !data.isEmpty { said.add(data) }
                allSaid.signal()
            }.start()
            Thread {
                var lines = Lines()
                while case let data = output.fileHandleForReading.availableData, !data.isEmpty {
                    for line in lines.add(data) {
                        do {
                            stream.yield(try Snapshot.parse(line))
                        } catch is Snapshot.UnknownVersion {
                            stream.finish(throwing: Failure.tooNew)
                        } catch {
                            stream.finish(throwing: Failure.stopped("gradleq watch printed something unexpected: \(error)"))
                        }
                    }
                }
                process.waitUntilExit()
                allSaid.wait()
                stream.finish(throwing: failure(said.text, code: process.terminationStatus))
            }.start()
        }
    }

    static func failure(_ said: String, code: Int32) -> Failure {
        if said.contains("invalid choice: 'watch'") { return .tooOld }
        let last = said.split(separator: "\n").last.map(String.init) ?? ""
        return .stopped(last.isEmpty ? "gradleq watch ended with code \(code)" : last)
    }
}

/// Cuts a stream of bytes into lines.
struct Lines {
    private var rest = Data()

    mutating func add(_ data: Data) -> [Data] {
        rest.append(data)
        var parts = rest.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false)
        rest = Data(parts.removeLast())
        return parts.filter { !$0.isEmpty }.map { Data($0) }
    }
}

/// The end of what was written to it, from any thread.
private final class Tail: @unchecked Sendable {
    private let lock = NSLock()
    private var data = Data()

    func add(_ new: Data) {
        lock.withLock { data = Data((data + new).suffix(4096)) }
    }

    var text: String { lock.withLock { String(decoding: data, as: UTF8.self) } }
}
