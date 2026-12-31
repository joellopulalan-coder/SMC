import SwiftUI

struct OverviewTab: View {
    @EnvironmentObject private var monitor: SensorMonitor
    let isWide: Bool

    var body: some View {
        NowCard(large: true)
        if let d = monitor.overdraw {
            OverdrawNotice(deficit: d, adapterWatts: monitor.power.adapterWatts)
        }
        Columns(isWide: isWide) {
            LoadPanel()
            if !monitor.fanless { FanPanel() }
        } right: {
            TemperaturePanel()
            PowerPanel()
        }
    }
}

// MARK: Panels with a chart

/// Names a line in a chart, with its current value.
struct ChartKey: View {
    let title: String
    let color: Color
    let value: String

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(title).foregroundStyle(.secondary)
            Text(value).monospacedDigit()
        }
        .font(.subheadline)
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}

private struct TemperaturePanel: View {
    @EnvironmentObject private var monitor: SensorMonitor
    @EnvironmentObject private var settings: SettingsStore

    private var takeover: Double? { monitor.fanless ? nil : settings.activeTakeover }

    var body: some View {
        Panel(tr("Temperature")) {
            if let t = takeover {
                Text(tr("takeover %@", "\(Int(t)) °C")).font(.subheadline).foregroundStyle(.secondary)
            }
            ChartKey(title: "CPU", color: .orange, value: "\(Int(monitor.cpuMax.rounded()))°")
                .help(tr("average %@", "\(Int(monitor.cpuAvg)) °C"))
            ChartKey(title: "GPU", color: .purple, value: "\(Int(monitor.gpuMax.rounded()))°")
                .help(tr("average %@", "\(Int(monitor.gpuAvg)) °C"))
        } content: {
            HistoryChart(dates: monitor.history.map(\.date),
                         series: [.init(color: .orange, values: monitor.history.map(\.cpu)),
                                  .init(color: .purple, values: monitor.history.map(\.gpu))],
                         range: 30...105, marks: [40, 60, 80, 100], unit: "°", limit: takeover, height: 194)
        }
    }
}

struct FanPanel: View {
    @EnvironmentObject private var monitor: SensorMonitor
    var height: CGFloat = 120

    var body: some View {
        let top = max(monitor.fans.map(\.maxRPM).max() ?? 8000, 1000)
        Panel(tr("Fan speed")) {
            ForEach(monitor.fans) { fan in
                ChartKey(title: tr("Fan %@", "\(fan.id + 1)"), color: .blue, value: "\(Int(fan.rpm))")
            }
        } content: {
            HistoryChart(dates: monitor.history.map(\.date),
                         series: [.init(color: .blue, values: monitor.history.map(\.rpm), isFilled: true)],
                         range: 0...top, marks: [0, 2000, 4000, 6000], height: height)
        }
    }
}

// MARK: Load

private struct LoadPanel: View {
    @EnvironmentObject private var monitor: SensorMonitor

    var body: some View {
        let topology = monitor.topology
        Panel(tr("Load")) {
            Text(summary(topology)).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
        } content: {
            ForEach(topology.types) { type in
                CoreTypeRow(type: type, loads: monitor.coreLoads, average: monitor.load(of: type))
            }
            if let gpu = monitor.gpuLoad {
                GPULoadRow(load: gpu, cores: topology.gpuCores)
            }
            chart(topology)
        }
    }

    private func chart(_ topology: CPUTopology) -> some View {
        HistoryChart(dates: monitor.history.map(\.date),
                     series: topology.types.map { type in
                         .init(color: type.color, values: monitor.history.map { ($0.typeLoads.indices.contains(type.id) ? $0.typeLoads[type.id] : 0) * 100 })
                     } + [.init(color: .purple, values: monitor.history.map { ($0.gpuLoad ?? 0) * 100 })],
                     range: 0...100, marks: [0, 50, 100], unit: "%", height: 100)
    }

    private func summary(_ t: CPUTopology) -> String {
        var parts = [t.chip, tr("%@ CPU cores", "\(t.cpuCount)")]
        if let gpu = t.gpuCores { parts.append(tr("%@-core GPU", "\(gpu)")) }
        return parts.joined(separator: " · ")
    }
}

private struct LoadHeader<Extra: View>: View {
    let title: String
    let color: Color
    let cores: Int?
    let load: Double
    @ViewBuilder var extra: Extra

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(title).font(.subheadline.weight(.semibold))
            if let cores { Text(tr("%@ cores", "\(cores)")).font(.caption).foregroundStyle(.secondary) }
            extra
            Spacer()
            Percent(value: load).font(.subheadline.weight(.semibold))
        }
    }
}

private struct CoreTypeRow: View {
    let type: CoreType
    let loads: [Double]
    let average: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            LoadHeader(title: type.title, color: type.color, cores: type.cores.count, load: average) {}
            // One bar per core; a wider gap separates clusters.
            HStack(spacing: 12) {
                ForEach(type.clusters.indices, id: \.self) { i in
                    HStack(spacing: 4) {
                        ForEach(type.clusters[i], id: \.self) { cpu in
                            let load = loads.indices.contains(cpu) ? loads[cpu] : 0
                            CoreBar(load: load, color: type.color)
                                .help("CPU \(cpu) · \(Int((load * 100).rounded()))%")
                        }
                    }
                }
            }
            .accessibilityHidden(true) // the line above has the average
        }
    }
}

struct CoreBar: View {
    let load: Double
    let color: Color
    var height: CGFloat = 40
    var radius: CGFloat = 6

    var body: some View {
        ZStack(alignment: .bottom) {
            Rectangle().fill(color.opacity(0.16))
            Rectangle().fill(color).frame(height: height * min(max(load, 0), 1))
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .clipShape(.rect(cornerRadius: radius, style: .continuous))
    }
}

private struct GPULoadRow: View {
    let load: Double
    let cores: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            LoadHeader(title: "GPU", color: .purple, cores: cores, load: load) {
                // The driver reports the share of time the GPU had work, not how much of its capacity is used.
                InfoMark(text: tr("Share of time the GPU had work, not how much of its power is used: at light load it runs at a low clock, so even drawing the desktop on large or high-refresh displays can keep it busy most of the time."))
            }
            LevelBar(fraction: load, color: .purple)
        }
    }
}

// MARK: Power

private struct PowerPanel: View {
    @EnvironmentObject private var monitor: SensorMonitor

    var body: some View {
        let p = monitor.power
        Panel(tr("Power")) {
            HStack(spacing: 8) {
                StatTile(title: tr("System"), value: number(p.system), unit: "W", detail: tr("total power draw"),
                         tint: monitor.overdraw == nil ? .primary : .warmText)
                if p.hasBattery {
                    StatTile(title: tr("Adapter"), value: number(p.adapterIn), unit: "W",
                             detail: p.adapterWatts.map { tr("%@ adapter", "\($0) W") } ?? tr("not connected"))
                    StatTile(title: tr("Battery"), value: p.batteryPercent.map { "\($0)" } ?? "–", unit: "%", detail: batteryDetail(p))
                }
            }
            HistoryChart(dates: monitor.history.map(\.date),
                         series: [.init(color: .yellow, values: monitor.history.map(\.power), isFilled: true)],
                         range: 0...max(monitor.history.map(\.power).max() ?? 0, 40) * 1.1, marks: [0, 25, 50, 100, 150], unit: " W", height: 127)
        }
    }

    private func number(_ watts: Double?) -> String { watts.map { "\(Int($0.rounded()))" } ?? "–" }

    private func batteryDetail(_ p: PowerReading) -> String {
        if let b = p.battery, abs(b) >= 0.5 {
            return b > 0 ? tr("charging at %@", formatWatts(b)) : tr("discharging %@", formatWatts(-b))
        }
        return p.externalConnected ? tr("not charging") : tr("on battery")
    }
}
