import SwiftUI

/// Which apps and processes the load comes from.
struct ActivityTab: View {
    @EnvironmentObject private var monitor: SensorMonitor
    @AppStorage("activitySort") private var sort = "cpu"

    private var rows: [ProcessGroup] {
        let list = monitor.processes
        let sorted: [ProcessGroup]
        switch sort {
        case "energy": sorted = list.sorted { $0.watts > $1.watts }
        case "gpu": sorted = list.sorted { ($0.usingGPU ? 1 : 0, $0.cpu) > ($1.usingGPU ? 1 : 0, $1.cpu) }
        default: sorted = list.sorted { $0.cpu > $1.cpu }
        }
        return Array(sorted.prefix(12))
    }

    var body: some View {
        let rows = rows
        let scale = max(rows.map { sort == "energy" ? $0.watts : $0.cpu }.max() ?? 1, 0.001)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(tr("Activity")).font(.headline)
                InfoMark(text: tr("CPU: 100%% is one full core (%@ cores in total). Power is the energy macOS attributes to each process. GPU marks apps that sent work to the GPU in the last seconds; macOS doesn't report a reliable GPU percentage per app. Processes of other users and the system can only be read as a total.", "\(monitor.topology.cpuCount)"))
                Spacer()
                PillPicker(label: tr("Sort by"), selection: $sort, options: [
                    .init(value: "cpu", title: "CPU"), .init(value: "energy", title: tr("Power")), .init(value: "gpu", title: "GPU"),
                ])
                .frame(width: 260)
            }
            .padding(.horizontal, 6)

            if rows.isEmpty {
                Text(tr("Measuring…")).foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 160)
            } else {
                VStack(spacing: 0) {
                    ForEach(rows) { group in
                        ActivityRow(group: group, share: (sort == "energy" ? group.watts : group.cpu) / scale)
                    }
                    if monitor.otherCPU >= 0.5 { other }
                }
            }
        }
        .card(padding: 14)
    }

    private var other: some View {
        HStack(spacing: 12) {
            Image(systemName: "ellipsis").frame(width: 32, height: 32).background(.primary.opacity(0.06), in: Look.shape(8))
            Text(tr("Other system processes"))
            Spacer()
            Text(verbatim: formatCPU(monitor.otherCPU)).monospacedDigit().frame(width: 64, alignment: .trailing)
            Color.clear.frame(width: 70, height: 1)
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
    }
}

func formatCPU(_ v: Double) -> String {
    v < 10 ? v.formatted(.number.precision(.fractionLength(1))) + "%" : "\(Int(v.rounded()))%"
}

/// Like a track in a queue: the icon as a cover, a name with a line below it, and the numbers at the end.
private struct ActivityRow: View {
    let group: ProcessGroup
    let share: Double
    @StateObject private var hover = Hover()

    var body: some View {
        HStack(spacing: 12) {
            Image(nsImage: AppIcons.icon(for: group.bundlePath)).resizable().scaledToFit().frame(width: 32, height: 32)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(group.name).lineLimit(1).truncationMode(.middle)
                    if group.usingGPU {
                        Text(verbatim: "GPU")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6).padding(.vertical, 1)
                            .background(.purple.opacity(0.22), in: .capsule)
                            .help(tr("Sent work to the GPU in the last seconds"))
                    }
                    if group.processCount > 1 {
                        Text(tr("%@ processes", "\(group.processCount)")).font(.caption).foregroundStyle(.secondary)
                    }
                }
                LevelBar(fraction: share, color: .orange, hasHandle: false)
            }
            Text(verbatim: formatCPU(group.cpu)).monospacedDigit().fontWeight(.semibold).frame(width: 64, alignment: .trailing)
            Text(formatWatts(group.watts)).monospacedDigit().foregroundStyle(.secondary).frame(width: 70, alignment: .trailing)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(.primary.opacity(hover.isOn ? 0.08 : 0), in: Look.shape(10))
        .onHover { hover.isOn = $0 }
        .accessibilityElement(children: .combine)
    }
}
