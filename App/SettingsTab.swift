import SwiftUI

struct SettingsTab: View {
    let isWide: Bool

    var body: some View {
        Columns(isWide: isWide) {
            MenuBarSettings()
        } right: {
            ServicePanel()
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
    @AppStorage(MenuBarItem.storageKey) private var itemsRaw = MenuBarItem.defaultRaw
    @AppStorage(MenuBarItem.overdrawKey) private var overdrawWarning = true

    var body: some View {
        Panel(tr("Menu bar")) {
            Text(tr("Choose what appears next to the icon in the menu bar.")).font(.subheadline).foregroundStyle(.secondary)
            VStack(spacing: 0) {
                ForEach(MenuBarItem.allCases) { item in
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
    @EnvironmentObject private var helper: HelperManager
    @EnvironmentObject private var settings: SettingsStore

    var body: some View {
        Panel(tr("Background service")) {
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
            Divider()
            SettingRow(title: tr("Open SMC Fan at login"), isOn: Binding(
                get: { helper.launchAtLogin },
                set: { helper.setLaunchAtLogin($0) }
            ))
            if let error = helper.lastError {
                Label(error, systemImage: "xmark.octagon.fill").font(.caption).foregroundStyle(.red)
            }
        }
    }

    private func install() {
        if helper.install() { settings.writeConfig() }
    }
}
