import Foundation
import Observation
import QueueCore

/// What the app shows, kept up to date by one `gradleq watch`.
@MainActor @Observable
final class AppModel {
    enum Connection: Equatable {
        case starting, live, notFound, tooOld, tooNew
        case failed(String)
    }

    static let intervals = [1, 2, 5, 10, 30]

    var connection = Connection.starting
    /// The last one that came; it stays while the connection is lost.
    var snapshot: Snapshot?
    var history = History()
    /// Jobs that were asked to end and have not ended yet.
    var cancelling: Set<Int> = []
    var cancelErrors: [Int: String] = [:]

    /// Seconds between two looks at the queue.
    var interval: Int {
        didSet {
            guard interval != oldValue else { return }
            settings.set(interval, forKey: "interval")
            restart()
        }
    }

    @ObservationIgnored private let settings: UserDefaults
    @ObservationIgnored private var reader: Task<Void, Never>?
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []
    @ObservationIgnored private var heard = SuspendingClock.now
    @ObservationIgnored private var retry: Task<Void, Never>?

    init(settings: UserDefaults = .standard) {
        self.settings = settings
        let interval = settings.integer(forKey: "interval")
        self.interval = AppModel.intervals.contains(interval) ? interval : 2
    }

    var gradleq: Gradleq? { Gradleq.find(chosen: settings.string(forKey: "gradleq")) }

    /// Somebody installed it where the app does not look.
    func choose(gradleq path: String) {
        settings.set(path, forKey: "gradleq")
        restart()
    }

    func start() {
        tasks = [
            Task { [weak self] in
                while let self, !Task.isCancelled {
                    let reader = Task { await self.read() }
                    self.reader = reader
                    await reader.value
                    if self.connection == .live || self.connection == .starting { continue }
                    let retry = Task { _ = try? await Task.sleep(for: .seconds(5)) }
                    self.retry = retry
                    await retry.value
                }
            },
            Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(5))
                    self?.checkSilence()
                }
            },
        ]
    }

    func stop() {
        tasks.forEach { $0.cancel() }
        restart()
    }

    private func restart() {
        reader?.cancel()
        retry?.cancel()
    }

    private func read() async {
        guard let gradleq else {
            connection = .notFound
            return
        }
        heard = .now
        do {
            for try await snapshot in Watch.snapshots(of: gradleq, every: interval) { take(snapshot) }
        } catch let failure as Watch.Failure {
            guard !Task.isCancelled else { return }
            switch failure {
            case .tooOld: connection = .tooOld
            case .tooNew: connection = .tooNew
            case .stopped(let why): connection = .failed(why)
            }
        } catch {
            connection = .failed(error.localizedDescription)
        }
    }

    func take(_ snapshot: Snapshot) {
        heard = .now
        connection = .live
        history.add(snapshot.readings, now: snapshot.time, gap: Double(interval) * 3 + 5)
        self.snapshot = snapshot
        let active = Set(snapshot.jobs.map(\.id))
        cancelErrors = cancelErrors.filter { active.contains($0.key) }
    }

    /// The clock stands still while the computer sleeps.
    private func checkSilence() {
        guard connection == .live || connection == .starting, reader != nil,
              heard.duration(to: .now) > .seconds(interval * 3 + 10) else { return }
        connection = .failed("gradleq watch does not answer")
        reader?.cancel()
    }

    func cancel(_ job: Int) {
        guard let gradleq, cancelling.insert(job).inserted else { return }
        cancelErrors[job] = nil
        Task {
            let error = await gradleq.cancel(job)
            cancelling.remove(job)
            cancelErrors[job] = error
        }
    }

    func job(_ id: Int) -> Job? {
        snapshot?.jobs.first { $0.id == id } ?? snapshot?.finished.first { $0.id == id }
    }
}
