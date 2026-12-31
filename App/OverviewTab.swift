import Charts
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
            FanPanel()
        } right: {
            TemperaturePanel()
            PowerPanel()
        }
    }
}

// MARK: Charts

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

extension View {
    /// Hardly visible grid lines and a few times below, so the line itself stands out.
    func quietAxes(_ values: [Double], unit: String) -> some View {
        chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisValueLabel(format: .dateTime.hour().minute())
            }
        }
        .chartYAxis {
            AxisMarks(values: values) { value in
                AxisGridLine().foregroundStyle(.primary.opacity(0.08))
                AxisValueLabel { Text(verbatim: "\(Int(value.as(Double.self) ?? 0))\(unit)") }
            }
        }
        .chartLegend(.hidden)
    }
}

private let line = StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round)

private func fade(_ color: Color) -> LinearGradient {
    LinearGradient(colors: [color.opacity(0.35), color.opacity(0)], startPoint: .top, endPoint: .bottom)
}

private struct TemperaturePanel: View {
    @EnvironmentObject private var monitor: SensorMonitor
    @EnvironmentObject private var settings: SettingsStore

    var body: some View {
        Panel(tr("Temperature")) {
            ChartKey(title: "CPU", color: .orange, value: "\(Int(monitor.cpuMax.rounded()))°")
                .help(tr("average %@", "\(Int(monitor.cpuAvg)) °C"))
            ChartKey(title: "GPU", color: .purple, value: "\(Int(monitor.gpuMax.rounded()))°")
                .help(tr("average %@", "\(Int(monitor.gpuAvg)) °C"))
        } content: {
            Chart {
                ForEach(monitor.history) { s in
                    LineMark(x: .value("Time", s.date), y: .value("°C", s.cpu), series: .value("Sensor", "CPU"))
                        .foregroundStyle(.orange)
                    LineMark(x: .value("Time", s.date), y: .value("°C", s.gpu), series: .value("Sensor", "GPU"))
                        .foregroundStyle(.purple)
                }
                .lineStyle(line)
                .interpolationMethod(.monotone)
                if let t = settings.activeTakeover {
                    RuleMark(y: .value("Takeover", t))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 4]))
                        .foregroundStyle(.secondary)
                        .annotation(position: .top, alignment: .leading, spacing: 2) {
                            Text(tr("takeover %@", "\(Int(t)) °C")).font(.caption2).foregroundStyle(.secondary)
                        }
                }
            }
            .chartYScale(domain: 30...105)
            .quietAxes([40, 60, 80, 100], unit: "°")
            .frame(height: 194)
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
            Chart(monitor.history) { s in
                AreaMark(x: .value("Time", s.date), y: .value("rpm", s.rpm)).foregroundStyle(fade(.blue))
                    .interpolationMethod(.monotone)
                LineMark(x: .value("Time", s.date), y: .value("rpm", s.rpm)).foregroundStyle(.blue)
                    .lineStyle(line).interpolationMethod(.monotone)
            }
            .chartYScale(domain: 0...top)
            .quietAxes([0, 2000, 4000, 6000], unit: "")
            .frame(height: height)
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
        Chart {
            ForEach(monitor.history) { s in
                ForEach(topology.types) { type in
                    if s.typeLoads.indices.contains(type.id) {
                        LineMark(x: .value("Time", s.date), y: .value("%", s.typeLoads[type.id] * 100),
                                 series: .value("Type", type.systemName))
                            .foregroundStyle(type.color)
                    }
                }
                if let gpu = s.gpuLoad {
                    LineMark(x: .value("Time", s.date), y: .value("%", gpu * 100), series: .value("Type", "GPU"))
                        .foregroundStyle(.purple)
                }
            }
            .lineStyle(line)
            .interpolationMethod(.monotone)
        }
        .chartYScale(domain: 0...100)
        .quietAxes([0, 50, 100], unit: "%")
        .frame(height: 100)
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
                         tint: monitor.overdraw == nil ? .primary : .orange)
                StatTile(title: tr("Adapter"), value: number(p.adapterIn), unit: "W",
                         detail: p.adapterWatts.map { tr("%@ adapter", "\($0) W") } ?? tr("not connected"))
                StatTile(title: tr("Battery"), value: p.batteryPercent.map { "\($0)" } ?? "–", unit: "%", detail: batteryDetail(p))
            }
            Chart(monitor.history) { s in
                AreaMark(x: .value("Time", s.date), y: .value("W", s.power)).foregroundStyle(fade(.yellow))
                    .interpolationMethod(.monotone)
                LineMark(x: .value("Time", s.date), y: .value("W", s.power)).foregroundStyle(.yellow)
                    .lineStyle(line).interpolationMethod(.monotone)
            }
            .chartYScale(domain: 0...max(monitor.history.map(\.power).max() ?? 0, 40) * 1.1)
            .quietAxes([0, 25, 50, 100, 150], unit: " W")
            .frame(height: 127)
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
