import SwiftUI

struct StressTab: View {
    @EnvironmentObject private var monitor: SensorMonitor
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var stress: StressTest
    @EnvironmentObject private var helper: HelperManager

    /// What cooled the Mac: without a running service that is macOS, whatever profile is chosen.
    private var cooling: String {
        if monitor.fanless { return monitor.topology.chip }
        let noService = helper.state == .notInstalled || helper.state == .stopped
        return (noService ? FanProfile.macOS : settings.profile).title
    }

    var body: some View {
        Panel(tr("Stress test")) {
            Text(monitor.fanless
                 ? tr("Fully loads the CPU and/or GPU and measures how much performance your Mac loses to heat.")
                 : tr("Fully loads the CPU and/or GPU and measures how much performance your Mac loses to heat. Run the same test with different fan profiles to compare them."))
                .font(.subheadline).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: Look.gap) {
                PillPicker(label: tr("Load"), selection: $stress.mode,
                           options: StressMode.allCases.map { .init(value: $0, title: $0.title) })
                    .frame(maxWidth: 280)
                PillPicker(label: tr("Duration"), selection: $stress.duration,
                           options: StressDuration.allCases.map { .init(value: $0, title: $0.title) })
                    .frame(maxWidth: 380)
            }
            .disabled(stress.running)

            if stress.running { live }

            HStack {
                if stress.gpuUnavailable {
                    Label(tr("GPU test unavailable (Metal couldn't start)."), systemImage: "exclamationmark.triangle.fill")
                        .font(.caption).foregroundStyle(Color.warmText)
                }
                Spacer()
                if stress.running {
                    Button { stress.stop() } label: { Label(tr("Stop"), systemImage: "stop.fill") }
                        .buttonStyle(PillButtonStyle(tint: Color(hex: 0xC81E1E), prominent: true))
                } else {
                    Button { stress.start(monitor: monitor, profile: cooling) } label: {
                        Label(tr("Start test"), systemImage: "play.fill")
                    }
                    .buttonStyle(PillButtonStyle(prominent: true))
                }
            }
        }
        if !stress.results.isEmpty { StressResults() }
    }

    private var live: some View {
        VStack(spacing: Look.gap) {
            VStack(spacing: 2) {
                if stress.remaining != nil {
                    LevelBar(fraction: Double(stress.elapsed) / Double(stress.duration.rawValue), wave: 1)
                }
                HStack {
                    if let remaining = stress.remaining {
                        Text(verbatim: formatClock(stress.elapsed))
                        Spacer()
                        Text(verbatim: "−" + formatClock(remaining))
                    } else {
                        Text(tr("Running for %@", formatClock(stress.elapsed)))
                        Spacer()
                    }
                }
                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                if stress.mode.usesCPU {
                    let f = formatFlops(stress.cpuScore ?? 0)
                    StatTile(title: tr("CPU score"), value: f.0, unit: f.1,
                             detail: tr("%@ cores at full load", "\(ProcessInfo.processInfo.activeProcessorCount)"))
                }
                if stress.mode.usesGPU {
                    let f = formatFlops(stress.gpuScore ?? 0)
                    StatTile(title: tr("GPU score"), value: f.0, unit: f.1, detail: "Metal compute")
                }
                StatTile(title: tr("Hottest sensor"), value: "\(Int(monitor.hottest.rounded()))", unit: "°C",
                         detail: monitor.fanless ? tr("This Mac has no fans") : tr("fans %@", formatRPM(monitor.averageRPM)), tint: temperatureColor(monitor.hottest))
                StatTile(title: tr("Power draw"), value: "\(Int((monitor.power.system ?? 0).rounded()))", unit: "W",
                         detail: monitor.overdraw.map { tr("battery adds %@", formatWatts($0)) } ?? tr("adapter keeps up"),
                         tint: monitor.overdraw == nil ? .primary : .warmText)
            }
        }
    }
}

private struct StressResults: View {
    @EnvironmentObject private var stress: StressTest

    var body: some View {
        Panel(tr("Results")) {
            InfoMark(text: tr("Score = average over the first seconds. The percentage is how much lower the score was at the end (thermal throttling)."))
            Button(tr("Clear")) { stress.clearResults() }
                .buttonStyle(PillButtonStyle())
                .disabled(stress.running)
        } content: {
            VStack(spacing: 8) {
                ForEach(stress.results) { ResultRow(result: $0) }
            }
        }
    }
}

/// One test: which profile and when, then the scores with what was lost to heat.
private struct ResultRow: View {
    let result: StressResult

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(result.profile).fontWeight(.semibold)
                Text(verbatim: "\(result.mode.title) · \(formatClock(result.seconds)) · "
                     + result.date.formatted(.dateTime.day().month(.abbreviated).hour().minute()))
                    .font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            score("CPU", result.cpuStart, result.cpuDrop)
            score("GPU", result.gpuStart, result.gpuDrop)
            cell(tr("Max"), "\(Int(result.maxTemp)) °C").frame(width: 56, alignment: .trailing)
            cell(tr("Avg."), formatWatts(result.avgPower)).frame(width: 52, alignment: .trailing)
            cell(tr("Shortfall"), result.maxDeficit.map { "−" + formatWatts($0) } ?? "–")
                .frame(width: 72, alignment: .trailing)
        }
        .lineLimit(1)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.primary.opacity(0.06), in: Look.shape(12))
        .accessibilityElement(children: .combine)
    }

    private func score(_ title: String, _ start: Double?, _ drop: Double?) -> some View {
        let f = start.map(formatFlops)
        return cell(title, f.map { "\($0.0) \($0.1)" } ?? "–",
                    drop.map { $0 < 1 ? "±0%" : "−\(Int($0.rounded()))%" } ?? "", (drop ?? 0) >= 5 ? .warmText : .secondary)
            .frame(width: 104, alignment: .trailing)
    }

    private func cell(_ title: String, _ value: String, _ detail: String = "", _ color: Color = .secondary) -> some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(verbatim: value).monospacedDigit()
            HStack(spacing: 4) {
                Text(title).foregroundStyle(.secondary)
                if !detail.isEmpty { Text(verbatim: detail).monospacedDigit().foregroundStyle(color) }
            }
            .font(.caption)
        }
    }
}
