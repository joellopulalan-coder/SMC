import SwiftUI

enum DashboardTab: String, CaseIterable {
    case overview, activity, fans, test, settings

    var title: String {
        switch self {
        case .overview: tr("Overview")
        case .activity: tr("Activity")
        case .fans: tr("Fans")
        case .test: tr("Test")
        case .settings: tr("Settings")
        }
    }

    var symbol: String {
        switch self {
        case .overview: "gauge.with.dots.needle.33percent"
        case .activity: "list.bullet"
        case .fans: "fan"
        case .test: "flame"
        case .settings: "gearshape"
        }
    }
}

struct DashboardView: View {
    @EnvironmentObject private var monitor: SensorMonitor
    @EnvironmentObject private var helper: HelperManager
    @AppStorage("dashboardTab") private var tab = DashboardTab.overview
    /// SwiftUI keeps a closed Window alive; without this flag the charts keep redrawing every 2 s.
    /// (Not @State: that is a macro whose plugin the Command Line Tools don't ship.)
    @StateObject private var window = WindowState()

    private var tabs: [DashboardTab] { DashboardTab.allCases.filter { $0 != .fans || !monitor.fanless } }
    private var shownTab: DashboardTab { tabs.contains(tab) ? tab : .overview }

    private static let barHeight: CGFloat = 60

    var body: some View {
        Group {
            if window.visible { content } else { Color.clear }
        }
        .frame(minWidth: 720, minHeight: 560)
        .background(WindowAccessor { window.attach($0) })
        .onReceive(window.$visible) { monitor.dashboardVisible = $0 }
    }

    private var content: some View {
        GeometryReader { geometry in
            let isWide = geometry.size.width >= 940
            ScrollView {
                VStack(spacing: Look.gap) {
                    if helper.state != .running, !monitor.fanless { ServiceBanner(showsError: shownTab != .settings) } // there the error has its own place
                    if shownTab != .settings { UpdateNotice() } // there it has its own card
                    switch shownTab {
                    case .overview: OverviewTab(isWide: isWide)
                    case .activity: ActivityTab()
                    case .fans: FansTab(isWide: isWide)
                    case .test: StressTab()
                    case .settings: SettingsTab(isWide: isWide)
                    }
                }
                // On a large display the content stays readable instead of stretching along.
                .frame(maxWidth: 1280)
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
                .padding(.top, Self.barHeight)
                .frame(maxWidth: .infinity)
            }
            .overlay(alignment: .top) { tabBar.padding(.leading, isWide ? 0 : 60) } // clear of the window buttons
        }
        .ignoresSafeArea(.container, edges: .top)
    }

    /// Floats over the content, next to the window buttons.
    private var tabBar: some View {
        PillPicker(label: tr("Section"), selection: Binding(get: { shownTab }, set: { tab = $0 }),
                   options: tabs.map { .init(value: $0, title: $0.title, symbol: $0.symbol) })
            .frame(width: 560)
            .glass(in: .capsule)
            .padding(.top, 10)
    }
}

/// Lays out cards in two columns, or one when the window is narrow.
struct Columns<Left: View, Right: View>: View {
    let isWide: Bool
    @ViewBuilder let left: Left
    @ViewBuilder let right: Right

    var body: some View {
        let layout = isWide
            ? AnyLayout(HStackLayout(alignment: .top, spacing: Look.gap))
            : AnyLayout(VStackLayout(spacing: Look.gap))
        layout {
            VStack(spacing: Look.gap) { left }
            VStack(spacing: Look.gap) { right }
        }
    }
}

/// A card with a title, and optionally something at the end of the title line.
struct Panel<Trailing: View, Content: View>: View {
    let title: String
    @ViewBuilder let trailing: Trailing
    @ViewBuilder let content: Content

    init(_ title: String, @ViewBuilder trailing: () -> Trailing = { EmptyView() }, @ViewBuilder content: () -> Content) {
        self.title = title
        self.trailing = trailing()
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Text(title).font(.headline)
                Spacer(minLength: 8)
                trailing
            }
            content
        }
        .card()
    }
}

/// A small tile with one number.
struct StatTile: View {
    let title: String
    let value: String
    let unit: String
    let detail: String
    var tint: Color = .primary

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.subheadline).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value).font(.system(size: 26, weight: .semibold)).monospacedDigit().foregroundStyle(tint)
                Text(unit).font(.callout).foregroundStyle(.secondary)
            }
            Text(detail).font(.caption).foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.primary.opacity(0.06), in: Look.shape(12))
        .accessibilityElement(children: .combine)
    }
}

/// Shown while the background service is missing, outdated or stopped.
private struct ServiceBanner: View {
    @EnvironmentObject private var helper: HelperManager
    @EnvironmentObject private var settings: SettingsStore
    let showsError: Bool

    private var action: String {
        switch helper.state {
        case .outdated: tr("Update")
        case .stopped: tr("Restart")
        default: tr("Install")
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill").font(.title2).foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(helper.statusText).font(.headline)
                Text(helper.state == .outdated
                     ? tr("The service is still running, but this app has a newer version. Updating asks for your password.")
                     : tr("Without the background service, SMC Fan can only watch, not control the fans."))
                    .font(.subheadline).foregroundStyle(.secondary)
                if showsError, let error = helper.lastError {
                    Text(error).font(.caption).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            Button(action) {
                if helper.install() { settings.writeConfig() }
            }
            .buttonStyle(PillButtonStyle(prominent: true))
        }
        .padding(16)
        .background(.orange.opacity(0.14), in: Look.shape())
    }
}
