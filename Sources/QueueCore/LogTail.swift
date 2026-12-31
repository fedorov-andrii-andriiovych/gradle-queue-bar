import Foundation

/// The output of a job, read piece by piece while it grows. Only the end of a long one.
public struct LogTail: Sendable {
    public static let limit = 1 << 20

    public enum Failure: Error { case gone }

    private let path: String
    private let limit: Int
    private var offset: UInt64?
    /// The start of a line, or of a character, whose end is still to come.
    private var rest = Data()
    public private(set) var skipped = false

    public init(path: String, limit: Int = LogTail.limit) {
        self.path = path
        self.limit = limit
    }

    /// What is new, without colours. `atEnd`: nothing will follow, so the last line is given as it is.
    public mutating func read(atEnd: Bool) throws -> String {
        guard let file = FileHandle(forReadingAtPath: path) else { throw Failure.gone }
        defer { try? file.close() }
        let size = try file.seekToEnd()
        var from = offset ?? 0
        if size - min(from, size) > UInt64(limit) {
            from = size - UInt64(limit)
            rest = Data()
            skipped = true
        }
        try file.seek(toOffset: min(from, size))
        let cut = skipped && from != offset
        var data = try file.read(upToCount: limit) ?? Data()
        offset = from + UInt64(data.count)
        if cut, let end = data.firstIndex(of: UInt8(ascii: "\n")) { data = data[(end + 1)...] }
        rest.append(data)
        // A line is shown when it is whole; one without an end, a progress bar for example, after a while.
        guard let end = atEnd || rest.count > 1 << 16 ? rest.endIndex : rest.lastIndex(of: UInt8(ascii: "\n")).map({ $0 + 1 })
        else { return "" }
        let text = String(decoding: rest[..<end], as: UTF8.self)
        rest = Data(rest[end...])
        return LogTail.plain(text)
    }

    /// Without the escape sequences of a terminal.
    static func plain(_ text: String) -> String {
        guard text.contains("\u{1B}") || text.contains("\r") else { return text }
        return text.replacingOccurrences(of: "\u{1B}\\[[0-9;?]*[ -/]*[@-~]|\u{1B}\\][^\u{07}\u{1B}]*(\u{07}|\u{1B}\\\\)|\r(?=\n)",
                                         with: "", options: .regularExpression)
            .replacingOccurrences(of: "\r", with: "\n")
    }
}
