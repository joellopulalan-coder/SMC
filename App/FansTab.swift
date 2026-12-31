import Charts
import SwiftUI

/// The fan profile, its curve and what the fans did.
struct FansTab: View {
    @EnvironmentObject private var monitor: SensorMonitor
    @EnvironmentObject private var settings: SettingsStore
    let isWide: Bool

    var body: some View {
        NowCard(large: true)
        Columns(isWide: isWide) {
            Panel(settings.profile.title) {
                Text(settings.profile.subtitle).font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                CurveChart(profile: settings.profile, curve: settings.activeCurve, current: monitor.hottest)
                if settings.profile == .custom {
                    CurveEditor(curve: $settings.custom)
                }
            }
        } right: {
            FanPanel(height: 211)
        }
    }
}

private struct CurveChart: View {
    let profile: FanProfile
    let curve: Curve
    let current: Double

    private var points: [CurvePoint] { curve.points.sorted { $0.temp < $1.temp } }

    var body: some View {
        Chart {
            if profile == .max {
                RuleMark(y: .value("%", 100)).foregroundStyle(.blue).lineStyle(StrokeStyle(lineWidth: 3))
            } else if profile.usesCurve {
                // Ramp-down while cooling: from the first point back to minimum speed at the release threshold.
                if let first = points.first, first.temp > curve.release {
                    ForEach([CurvePoint(id: -1, temp: curve.release, pct: 0), first]) { p in
                        LineMark(x: .value("°C", p.temp), y: .value("%", p.pct), series: .value("Part", "ramp"))
                    }
                    .foregroundStyle(.blue.opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, dash: [2, 5]))
                }
                ForEach(points) { p in
                    LineMark(x: .value("°C", p.temp), y: .value("%", p.pct), series: .value("Part", "curve"))
                        .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                    PointMark(x: .value("°C", p.temp), y: .value("%", p.pct)).symbolSize(70)
                }
                .foregroundStyle(.blue)
            }
            RuleMark(x: .value("Now", min(max(current, 40), 100)))
                .foregroundStyle(temperatureColor(current))
                .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                .annotation(position: .top, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                    Text(tr("now %@", "\(Int(current)) °C")).font(.caption).foregroundStyle(.secondary)
                }
        }
        .chartXScale(domain: 40...100)
        .chartYScale(domain: 0...105)
        .chartXAxis {
            AxisMarks(values: [40, 60, 80, 100]) { value in
                AxisValueLabel { Text(verbatim: "\(value.as(Int.self) ?? 0)°") }
            }
        }
        .chartYAxis {
            AxisMarks(values: [0, 50, 100]) { value in
                AxisGridLine().foregroundStyle(.primary.opacity(0.08))
                AxisValueLabel { Text(verbatim: "\(value.as(Int.self) ?? 0)%") }
            }
        }
        .overlay {
            if profile == .macOS {
                Text(tr("macOS controls the fans")).foregroundStyle(.secondary)
            }
        }
        .padding(.top, 14) // room for the label above
        .frame(height: 184)
    }
}

private struct CurveEditor: View {
    @Binding var curve: Curve

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Text(tr("Take over from")).frame(width: 110, alignment: .leading)
                slider(tr("Take over from"), $curve.takeover, 45...85, step: 1, unit: " °C")
            }
            Text(tr("back to macOS below %@", "\(Int(curve.release)) °C")).font(.caption).foregroundStyle(.secondary)
            Divider()
            ForEach($curve.points) { $point in
                HStack(spacing: 12) {
                    let name = tr("Point %@", "\(point.id + 1)")
                    Text(name).frame(width: 60, alignment: .leading)
                    slider(name + ", " + tr("Temperature"), $point.temp, 45...100, step: 1, unit: " °C")
                    slider(name + ", " + tr("Fan speed"), $point.pct, 0...100, step: 5, unit: "%")
                }
            }
        }
        .font(.callout)
    }

    @ViewBuilder private func slider(_ label: String, _ value: Binding<Double>, _ range: ClosedRange<Double>,
                                     step: Double, unit: String) -> some View {
        let text = "\(Int(value.wrappedValue))\(unit)"
        Slider(value: steps(of: step, value), in: range) { Text(label) }.labelsHidden()
            .accessibilityValue(text)
            .accessibilityAdjustableAction { direction in // one step at a time; by itself a slider moves by a tenth
                let new = value.wrappedValue + (direction == .increment ? step : -step)
                if range.contains(new) { value.wrappedValue = new }
            }
        Text(verbatim: text).monospacedDigit().frame(width: 50, alignment: .trailing).accessibilityHidden(true)
    }

    /// Rounds without the tick marks of a stepped slider, and saves only real changes.
    private func steps(of step: Double, _ binding: Binding<Double>) -> Binding<Double> {
        Binding(
            get: { binding.wrappedValue },
            set: {
                let rounded = ($0 / step).rounded() * step
                if rounded != binding.wrappedValue { binding.wrappedValue = rounded }
            }
        )
    }
}
