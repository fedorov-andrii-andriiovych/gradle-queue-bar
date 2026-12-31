import Foundation

/// The gradleq command of this user.
public struct Gradleq: Equatable, Sendable {
    public var path: String

    public init(path: String) { self.path = path }

    /// An app gets no PATH from the shell, so the usual places are looked through.
    public static func find(chosen: String?, home: String = NSHomeDirectory(),
                            isExecutable: (String) -> Bool = FileManager.default.isExecutableFile) -> Gradleq? {
        let places = [
            chosen, "\(home)/.local/bin/gradleq", "/opt/homebrew/bin/gradleq", "/usr/local/bin/gradleq",
            "\(home)/.local/share/gradle-queue/bin/gradleq",
        ]
        return places.compactMap { $0 }.first(where: isExecutable).map(Gradleq.init)
    }

    public func process(_ arguments: [String]) -> Process {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        var environment = ProcessInfo.processInfo.environment
        // For `/usr/bin/env python3`.
        environment["PATH"] = (environment["PATH"].map { $0 + ":" } ?? "") + "/usr/bin:/bin:/opt/homebrew/bin:/usr/local/bin"
        process.environment = environment
        process.standardInput = FileHandle.nullDevice
        return process
    }

    /// nil when the job has ended, else what went wrong.
    public func cancel(_ job: Int) async -> String? {
        let process = process(["cancel", String(job)])
        let errors = Pipe()
        process.standardOutput = FileHandle.nullDevice
        process.standardError = errors
        do {
            try await process.runToEnd()
        } catch {
            return error.localizedDescription
        }
        if process.terminationStatus == 0 { return nil }
        let said = String(decoding: errors.fileHandleForReading.availableData, as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return said.isEmpty ? "job \(job) did not end" : said
    }
}

extension Process {
    fileprivate func runToEnd() async throws {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, any Error>) in
            terminationHandler = { _ in done.resume() }
            do {
                try run()
            } catch {
                terminationHandler = nil
                done.resume(throwing: error)
            }
        }
    }
}
