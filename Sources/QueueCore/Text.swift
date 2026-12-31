import Foundation

/// How things are written, the same as in `gradleq status`.
public enum Text {
    public static func duration(_ seconds: TimeInterval) -> String {
        let seconds = Int(seconds)
        if seconds < 60 { return "\(seconds)s" }
        let minutes = seconds / 60
        return minutes < 60 ? "\(minutes)m\(two(seconds % 60))s" : "\(minutes / 60)h\(two(minutes % 60))m"
    }

    private static func two(_ number: Int) -> String { number < 10 ? "0\(number)" : "\(number)" }

    public static func path(_ path: String, home: String = NSHomeDirectory()) -> String {
        path == home ? "~" : path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
    }

    public static func percent(_ value: Double) -> String { "\(Int(value.rounded()))%" }

    public static func state(_ job: Job) -> String {
        if job.lost == true { return "lost" }
        return job.serving && job.state == .running ? "serving" : job.state.rawValue
    }

    /// What there is to say about a job besides its state: why it waits, or how it ended.
    public static func note(_ job: Job) -> String {
        if job.lost == true { return "its queue process died; cancel it to clean up" }
        if !job.state.isFinished { return job.waiting }
        return [
            job.reason.isEmpty && job.exitCode != nil ? "exit code \(job.exitCode!)" : job.reason,
            pauses(job.pauses),
        ].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    public static func pauses(_ count: Int) -> String {
        count == 0 ? "" : count == 1 ? "paused once" : "paused \(count) times"
    }
}
