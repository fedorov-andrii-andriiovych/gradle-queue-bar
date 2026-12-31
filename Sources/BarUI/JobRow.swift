import QueueCore
import SwiftUI

struct JobRow: View {
    let model: AppModel
    let job: Job
    let now: Date
    let open: () -> Void
    @State private var hovered = false

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Button(action: open) { details.contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .help("Show the output")
                .accessibilityHint("Shows the output")
            if !job.state.isFinished { CancelButton(model: model, job: job) }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(hovered ? AnyShapeStyle(.quaternary.opacity(0.5)) : AnyShapeStyle(.clear))
        .onHover { hovered = $0 }
    }

    private var details: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: Style.icon(job).name).foregroundStyle(Style.icon(job).color).frame(width: 16)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(verbatim: "\(job.id)").foregroundStyle(.secondary)
                    Text(QueueCore.Text.state(job)).fontWeight(.medium)
                    Text(QueueCore.Text.duration(job.duration(at: now))).foregroundStyle(.secondary)
                    if !job.state.isFinished && job.pauses > 0 {
                        Text(QueueCore.Text.pauses(job.pauses)).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .monospacedDigit()
                Text(verbatim: job.command.joined(separator: " ")).font(.callout.monospaced()).truncationMode(.tail)
                Text(verbatim: QueueCore.Text.path(job.dir)).foregroundStyle(.secondary).truncationMode(.head)
                if !job.owner.isEmpty {
                    Text(verbatim: job.owner).foregroundStyle(.secondary).truncationMode(.middle)
                }
                if !note.isEmpty { Text(verbatim: note).lineLimit(3).fixedSize(horizontal: false, vertical: true) }
                if let error = model.cancelErrors[job.id] {
                    Text("Could not cancel: \(error)").foregroundStyle(Style.critical).lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .font(.callout)
            .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .help("\(job.command.joined(separator: " "))\n\(job.dir)")
    }

    private var note: String { QueueCore.Text.note(job) }
}

/// Asks once more in its own place: a dialog would close the panel.
struct CancelButton: View {
    let model: AppModel
    let job: Job
    @State private var asking = false

    var body: some View {
        if model.cancelling.contains(job.id) {
            HStack(spacing: 4) {
                ProgressView().controlSize(.small)
                Text("Cancelling").font(.callout).foregroundStyle(.secondary)
            }
        } else if asking {
            HStack(spacing: 4) {
                Button("Cancel job \(String(job.id))", role: .destructive) {
                    asking = false
                    model.cancel(job.id)
                }
                .tint(Style.critical)
                .buttonStyle(.borderedProminent)
                Button("Keep") { asking = false }
            }
            .controlSize(.small)
        } else {
            Button { asking = true } label: {
                Image(systemName: "xmark").font(.caption.weight(.semibold)).frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help("Cancel this job")
            .accessibilityLabel("Cancel job \(String(job.id))")
        }
    }
}
