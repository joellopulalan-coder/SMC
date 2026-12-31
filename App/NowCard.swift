import SwiftUI

/// The main card, at the top of both the menu bar panel and the dashboard: how hot it is, what the
/// fans do about it, and the profiles to change that. It takes on the color of the heat.
struct NowCard: View {
    @EnvironmentObject private var monitor: SensorMonitor
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var stress: StressTest
    @EnvironmentObject private var helper: HelperManager
    var radius: CGFloat = Look.radius
    /// Roomier in the dashboard.
    var large = false

    private var padding: CGFloat { large ? 14 : 10 }

    var body: some View {
        VStack(spacing: large ? 14 : 10) {
            HStack(spacing: 12) {
                cover
                VStack(alignment: .leading, spacing: 2) {
                    Text(stress.running ? tr("Stress test %@", stress.mode.title) : monitor.heat.title).font(.headline)
                    Text(subtitle).font(.subheadline).foregroundStyle(.white.opacity(0.9))
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: monitor.ready ? "\(Int(monitor.hottest.rounded()))°" : "–")
                    .font(.system(size: large ? 40 : 32, weight: .semibold))
                    .monospacedDigit()
                    .padding(.trailing, 6)
                    .accessibilityLabel(tr("Hottest sensor"))
                    .accessibilityValue("\(Int(monitor.hottest.rounded())) °C")
            }
            if !monitor.fans.isEmpty { fans }
            if !monitor.fanless {
                ProfileButtons(showsAllNames: large)
                if let error = settings.writeError, helper.state != .notInstalled {
                    Label(error, systemImage: "exclamationmark.triangle.fill").font(.caption)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(padding)
        .foregroundStyle(.white) // not .primary: under glass that lets the background shine through
        .glass(monitor.heat.tint, in: Look.shape(radius))
        .environment(\.colorScheme, .dark)
        .animation(Look.motion, value: monitor.heat)
    }

    private var subtitle: String {
        if monitor.fanless { return tr("This Mac has no fans") }
        let percent = monitor.fans.first { $0.manual }.map { Int($0.fraction * 100) }
        return settings.profile.title + " · " + (percent.map { "SMC Fan \($0)%" } ?? tr("macOS in control"))
    }

    private var cover: some View {
        Look.shape(radius - padding)
            .fill(LinearGradient(colors: monitor.heat.cover, startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay {
                Image(systemName: stress.running ? "flame.fill" : monitor.fanless ? "thermometer.medium" : "fan.fill")
                    .font(.system(size: large ? 32 : 28))
                    .foregroundStyle(.white)
                    .contentTransition(.symbolEffect(.replace))
            }
            .frame(width: large ? 64 : 56, height: large ? 64 : 56)
            .accessibilityHidden(true)
    }

    /// Reads like a progress bar: from standing still to the highest speed. It waves while the fans turn.
    private var fans: some View {
        let top = monitor.fans.map(\.maxRPM).max() ?? 0
        let speed = top > 0 ? monitor.averageRPM / top : 0
        return VStack(spacing: 2) {
            LevelBar(fraction: speed, color: .white, wave: speed > 0 ? 0.35 + 0.65 * speed : 0)
            HStack {
                Text(verbatim: monitor.averageRPM > 0 ? formatRPM(monitor.averageRPM) : tr("fans off"))
                Spacer()
                if monitor.averageRPM > 0, monitor.fans.count > 1 {
                    Text(verbatim: monitor.fans.map { "\(Int($0.rpm))" }.joined(separator: " · "))
                        .accessibilityLabel(monitor.fans.map { tr("Fan %@", "\($0.id + 1)") + " \(Int($0.rpm)) rpm" }.joined(separator: ", "))
                }
                Spacer()
                Text(verbatim: formatRPM(top))
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.white.opacity(0.9))
        }
        .padding(.horizontal, 4)
    }
}

/// The five profiles as buttons. The chosen one gets a squarer shape, like a pressed key, and always shows its name.
struct ProfileButtons: View {
    @EnvironmentObject private var settings: SettingsStore
    let showsAllNames: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 6) {
            ForEach(FanProfile.allCases) { profile in
                let isChosen = settings.profile == profile, showsName = isChosen || showsAllNames
                Button {
                    withAnimation(reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.15)) { settings.profile = profile }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: profile.symbol).font(.body.weight(.medium))
                        if showsName { Text(profile.title).font(.callout.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8) }
                    }
                    .padding(.horizontal, showsName ? 8 : 0)
                    .frame(minWidth: 36, maxWidth: showsName ? .infinity : 36)
                    .frame(height: 36)
                    .background(.white.opacity(isChosen ? 0.3 : 0.12), in: .rect(cornerRadius: isChosen ? 12 : 18, style: .continuous))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .help(profile.title)
                .accessibilityLabel(profile.title)
                .accessibilityAddTraits(isChosen ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(tr("Profile"))
    }
}
