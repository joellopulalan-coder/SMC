import SwiftUI

struct SettingsTab: View {
    let isWide: Bool

    var body: some View {
        Columns(isWide: isWide) {
            MenuBarSettings()
        } right: {
            ServicePanel()
            UpdatePanel()
        }
    }
}

/// A switch with its explanation, over the full width of a card.
private struct SettingRow: View {
    let title: String
    var detail: String?
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                if let detail { Text(detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .padding(.vertical, 7)
    }
}

private struct MenuBarSettings: View {
    @EnvironmentObject private var monitor: SensorMonitor
    @AppStorage(MenuBarItem.storageKey) private var itemsRaw = MenuBarItem.defaultRaw
    @AppStorage(MenuBarItem.overdrawKey) private var overdrawWarning = true

    var body: some View {
        Panel(tr("Menu bar")) {
            Text(tr("Choose what appears next to the icon in the menu bar.")).font(.subheadline).foregroundStyle(.secondary)
            VStack(spacing: 0) {
                ForEach(MenuBarItem.allCases.filter { !$0.needsFans || !monitor.fanless }) { item in
                    SettingRow(title: item.title, detail: item.example, isOn: binding(for: item))
                    Divider()
                }
                SettingRow(title: tr("Warn when the adapter can't keep up"),
                           detail: tr("Warning icon plus the shortfall, e.g. −8 W, as soon as the battery helps out while plugged in"),
                           isOn: $overdrawWarning)
            }
        }
    }

    private func binding(for item: MenuBarItem) -> Binding<Bool> {
        Binding(
            get: { MenuBarItem.parse(itemsRaw).contains(item) },
            set: { on in
                var items = MenuBarItem.parse(itemsRaw)
                if on { items.insert(item) } else { items.remove(item) }
                itemsRaw = MenuBarItem.serialize(items)
            }
        )
    }
}

private struct ServicePanel: View {
    @EnvironmentObject private var monitor: SensorMonitor
    @EnvironmentObject private var helper: HelperManager
    @EnvironmentObject private var settings: SettingsStore

    var body: some View {
        // Without fans the service has nothing to do; if it is there anyway, it can still be removed.
        if monitor.fanless, helper.state == .notInstalled {
            Panel("SMC Fan") { loginSetting }
        } else {
            Panel(tr("Background service")) {
                service
                Divider()
                loginSetting
            }
        }
    }

    @ViewBuilder private var service: some View {
        HStack(spacing: 8) {
            ServiceDot(state: helper.state)
            Text(helper.statusText).fontWeight(.semibold)
        }
        Text(tr("The service runs as root in the background, also when this app is closed, and starts automatically at boot. When it stops or is removed, the fans go back to macOS."))
            .font(.subheadline).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        HStack(spacing: 8) {
            switch helper.state {
            case .notInstalled:
                Button(tr("Install"), action: install)
            case .outdated:
                Button(tr("Update"), action: install)
                Button(tr("Remove")) { helper.uninstall() }
            case .stopped, .running:
                Button(tr("Restart"), action: install)
                Button(tr("Remove")) { helper.uninstall() }
            }
        }
        .buttonStyle(PillButtonStyle())
    }

    @ViewBuilder private var loginSetting: some View {
        SettingRow(title: tr("Open SMC Fan at login"), isOn: Binding(
            get: { helper.launchAtLogin },
            set: { helper.setLaunchAtLogin($0) }
        ))
        ForEach([helper.lastError, helper.loginError].compactMap { $0 }, id: \.self) { error in
            Label(error, systemImage: "xmark.octagon.fill").font(.caption).foregroundStyle(Color.hotText)
        }
    }

    private func install() {
        if helper.install() { settings.writeConfig() }
    }
}

private struct UpdatePanel: View {
    @EnvironmentObject private var updates: UpdateChecker
    @Environment(\.openURL) private var openURL

    private var statusText: String {
        if let version = updates.available { return tr("Version %@ is available", version) }
        return switch updates.status {
        case .idle: tr("Installed version")
        case .checking: tr("Checking…")
        case .upToDate: tr("You have the newest version")
        case .failed: tr("Couldn't check for updates")
        }
    }

    var body: some View {
        Panel(tr("Updates")) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: "SMC Fan \(updates.current)").fontWeight(.semibold)
                    Text(statusText).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                if updates.available != nil {
                    Button(tr("Download")) { openURL(UpdateChecker.releasePage) }
                } else {
                    Button(tr("Check now")) { updates.check() }.disabled(updates.status == .checking)
                }
            }
            .buttonStyle(PillButtonStyle())
            Divider()
            SettingRow(title: tr("Check for updates automatically"),
                       detail: tr("Asks GitHub for the newest version, at most once a day. While this is off, the app makes no connections by itself."),
                       isOn: $updates.enabled)
        }
    }
}

/// Appears in the dashboard and the menu bar panel once a newer version is known.
struct UpdateNotice: View {
    @EnvironmentObject private var updates: UpdateChecker
    @Environment(\.openURL) private var openURL
    var radius: CGFloat = Look.radius

    var body: some View {
        if let version = updates.available {
            HStack(spacing: 12) {
                Image(systemName: "arrow.down.circle.fill").font(.title3).foregroundStyle(.blue)
                Text(tr("Version %@ is available", version)).font(.callout.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Button(tr("Download")) { openURL(UpdateChecker.releasePage) }.buttonStyle(PillButtonStyle())
            }
            .padding(14)
            .background(.blue.opacity(0.14), in: Look.shape(radius))
        }
    }
}
