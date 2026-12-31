import SwiftUI

struct MenuBarView: View {
    @EnvironmentObject private var monitor: SensorMonitor
    @EnvironmentObject private var helper: HelperManager
    @EnvironmentObject private var stress: StressTest
    @Environment(\.openWindow) private var openWindow

    private static let radius: CGFloat = 18

    var body: some View {
        VStack(spacing: 8) {
            NowCard(radius: Self.radius)

            if let d = monitor.overdraw {
                OverdrawNotice(deficit: d, adapterWatts: monitor.power.adapterWatts, radius: Self.radius)
            }
            if stress.running { stressRow }

            HStack(spacing: 8) {
                ChipTile(title: "CPU", temperature: monitor.cpuMax, load: monitor.cpuLoad, color: .orange)
                ChipTile(title: "GPU", temperature: monitor.gpuMax, load: monitor.gpuLoad, color: .purple)
            }
            CoreStrip(topology: monitor.topology, loads: monitor.coreLoads).card(padding: 12, radius: Self.radius)
            PowerRows(power: monitor.power).card(padding: 12, radius: Self.radius)

            if helper.state != .running, !monitor.fanless {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Text(helper.state == .notInstalled
                         ? tr("Install the background service to control the fans.")
                         : helper.statusText)
                        .font(.callout)
                }
                .card(padding: 12, radius: Self.radius)
            }
            UpdateNotice(radius: Self.radius)

            HStack(spacing: 8) {
                Button {
                    openWindow(id: "dashboard")
                    NSApp.activate(ignoringOtherApps: true)
                } label: {
                    Text(tr("Open dashboard")).frame(maxWidth: .infinity)
                }
                Button(tr("Quit")) { NSApp.terminate(nil) }
                    .help(monitor.fanless ? "" : tr("Quits the app. The background service keeps controlling the fans."))
            }
            .buttonStyle(PillButtonStyle())
            .padding(.top, 2)
        }
        .padding(10)
        .frame(width: 340)
    }

    private var stressRow: some View {
        HStack(spacing: 12) {
            Text(verbatim: formatClock(stress.elapsed)).monospacedDigit().fontWeight(.semibold)
            if stress.remaining != nil {
                LevelBar(fraction: Double(stress.elapsed) / Double(stress.duration.rawValue), wave: 1)
            } else {
                Spacer()
            }
            Button { stress.stop() } label: { Label(tr("Stop"), systemImage: "stop.fill") }
                .buttonStyle(PillButtonStyle())
        }
        .card(padding: 12, radius: Self.radius)
    }
}

private struct ChipTile: View {
    let title: String
    let temperature: Double
    let load: Double?
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: title).font(.subheadline).foregroundStyle(.secondary)
                Spacer()
                Text(verbatim: "\(Int(temperature.rounded()))°")
                    .font(.title3.weight(.semibold)).monospacedDigit().foregroundStyle(temperatureColor(temperature))
            }
            HStack(spacing: 8) {
                LevelBar(fraction: load ?? 0, color: color)
                if let load { Percent(value: load).font(.caption).foregroundStyle(.secondary).frame(width: 32, alignment: .trailing) }
            }
        }
        .card(padding: 12, radius: 18)
        .accessibilityElement(children: .combine)
    }
}

/// Compact per-core load: one thin bar per core, colored by core type.
private struct CoreStrip: View {
    let topology: CPUTopology
    let loads: [Double]

    var body: some View {
        HStack(alignment: .bottom, spacing: 10) {
            ForEach(topology.types) { type in
                HStack(spacing: 3) {
                    ForEach(type.cores, id: \.self) { cpu in
                        CoreBar(load: loads.indices.contains(cpu) ? loads[cpu] : 0, color: type.color, height: 26, radius: 3)
                    }
                }
                .help(type.title)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(tr("CPU load"))
    }
}

private struct PowerRows: View {
    let power: PowerReading

    private var batteryText: String {
        var s = power.batteryPercent.map { "\($0)%" } ?? "–"
        if let b = power.battery, abs(b) >= 0.5 {
            s += " · " + (b > 0 ? tr("charging %@", formatWatts(b)) : tr("discharging %@", formatWatts(-b)))
        } else if power.externalConnected {
            s += " · " + tr("on adapter")
        }
        return s
    }

    var body: some View {
        VStack(spacing: 8) {
            row("bolt.fill", tr("System"), power.system.map(formatWatts) ?? "–")
            if power.externalConnected {
                row("powerplug.fill", tr("Adapter"),
                    [power.adapterIn.map(formatWatts), power.adapterWatts.map { tr("max %@", "\($0) W") }]
                        .compactMap { $0 }.joined(separator: " · "))
            }
            if power.hasBattery {
                row(power.charging ? "battery.100percent.bolt" : "battery.75percent", tr("Battery"), batteryText)
            }
        }
        .font(.callout)
    }

    private func row(_ symbol: String, _ title: String, _ value: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).foregroundStyle(.secondary).frame(width: 20)
            Text(title)
            Spacer()
            Text(value).monospacedDigit().foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

struct OverdrawNotice: View {
    let deficit: Double
    let adapterWatts: Int?
    var radius: CGFloat = Look.radius

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "bolt.trianglebadge.exclamationmark.fill").font(.title3).foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(tr("Adapter can't keep up")).font(.headline)
                Text(adapterWatts.map { tr("The battery adds %@ on top of the %@ adapter.", formatWatts(deficit), "\($0)\u{00A0}W") }
                     ?? tr("The battery adds %@.", formatWatts(deficit)))
                    .font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.orange.opacity(0.14), in: Look.shape(radius))
    }
}

struct ServiceDot: View {
    let state: HelperManager.State

    var body: some View {
        Circle()
            .fill(state == .running ? Color.green : state == .notInstalled ? .gray : .orange)
            .frame(width: 8, height: 8)
    }
}
