// Draws the app's screens to PNG files with made-up readings, without showing a window.
// Built and run by Scripts/render.sh.
import SwiftUI

@main
enum Render {
    static let chip = CPUTopology(chip: "Apple M5 Max", types: [
        CoreType(id: 0, systemName: "Super", clusters: [Array(12...17)]),
        CoreType(id: 1, systemName: "Performance", clusters: [Array(0...5), Array(6...11)]),
    ], gpuCores: 32)

    @MainActor static func main() {
        let folder = URL(fileURLWithPath: CommandLine.arguments[1])
        NSApplication.shared.setActivationPolicy(.prohibited) // never in front, not in the Dock
        for (name, heat) in [("cool", Heat.cool), ("warm", .warm), ("hot", .hot)] {
            for dark in [true, false] where dark || heat == .cool {
                let suffix = dark ? "" : "-light"
                save(MenuBarView(), CGSize(width: 340, height: 0), heat, dark, folder.appending(path: "menu-\(name)\(suffix).png"))
            }
        }
        for tab in DashboardTab.allCases {
            UserDefaults.standard.set(tab.rawValue, forKey: "dashboardTab")
            let height: CGFloat = [.overview: 844, .activity: 554, .fans: 572, .test: 594, .settings: 684][tab]!
            let heat: Heat = tab == .test ? .hot : tab == .overview ? .warm : .cool
            save(DashboardView(), CGSize(width: 1080, height: height), heat, true, folder.appending(path: "dashboard-\(tab.rawValue).png"))
        }
        HelperManager.shown = .notInstalled
        for tab in [DashboardTab.fans, .test, .settings] { // without fans, .fans falls back to the overview
            UserDefaults.standard.set(tab.rawValue, forKey: "dashboardTab")
            save(DashboardView(), CGSize(width: 1080, height: 844), .warm, true, folder.appending(path: "fanless-\(tab.rawValue).png"), fanless: true)
        }
        save(MenuBarView(), CGSize(width: 340, height: 0), .warm, true, folder.appending(path: "fanless-menu.png"), fanless: true)
        HelperManager.shown = .running
        UserDefaults.standard.set("overview", forKey: "dashboardTab")
        save(DashboardView(), CGSize(width: 1080, height: 940), .cool, false, folder.appending(path: "dashboard-overview-light.png"))
        save(DashboardView(), CGSize(width: 720, height: 900), .cool, true, folder.appending(path: "dashboard-narrow.png"))
        save(DashboardView(), CGSize(width: 1800, height: 940), .hot, true, folder.appending(path: "dashboard-large.png"))
    }

    @MainActor static func save(_ view: some View, _ size: CGSize, _ heat: Heat, _ dark: Bool, _ file: URL, fanless: Bool = false) {
        // The light screens also show the notice of a newer version.
        UserDefaults.standard.set(!dark, forKey: UpdateChecker.enabledKey)
        UserDefaults.standard.set("99.0", forKey: "updateLatestVersion")
        UserDefaults.standard.set(heat == .cool ? "balanced" : "performance", forKey: "profile")
        UserDefaults.standard.set("temperature,fanSpeed,cpuGraph,systemPower", forKey: MenuBarItem.storageKey)
        let monitor = SensorMonitor(), stress = StressTest()
        var readings = snapshot(heat)
        if fanless { readings.fans = [] }
        monitor.show(readings, history: history(heat), topology: chip)
        stress.show(running: heat == .hot, results: results)

        let root = view
            .environmentObject(monitor).environmentObject(SettingsStore())
            .environmentObject(HelperManager()).environmentObject(stress).environmentObject(UpdateChecker())
            .frame(width: size.width).frame(height: size.height > 0 ? size.height : nil)
            .background(dark ? Color(white: 0.13) : Color(white: 0.96))
            .environment(\.colorScheme, dark ? .dark : .light)
        let host = NSHostingView(rootView: root)
        let window = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.contentView = host
        window.setContentSize(host.fittingSize)
        for _ in 0..<2 { RunLoop.main.run(until: Date().addingTimeInterval(0.1)); host.layoutSubtreeIfNeeded() }

        let scale: CGFloat = 2, bounds = host.bounds
        let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(bounds.width * scale), pixelsHigh: Int(bounds.height * scale),
                                     bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                     colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        image.size = bounds.size
        host.cacheDisplay(in: bounds, to: image)
        try! image.representation(using: .png, properties: [:])!.write(to: file)
        print(file.lastPathComponent, Int(bounds.width), "x", Int(bounds.height))
    }

    // MARK: Readings

    static func snapshot(_ heat: Heat) -> SensorMonitor.Snapshot {
        let hot = heat == .hot, warm = heat == .warm
        var s = SensorMonitor.Snapshot()
        (s.cpuMax, s.gpuMax) = hot ? (91, 86) : warm ? (72, 64) : (47, 44)
        (s.cpuAvg, s.gpuAvg) = (s.cpuMax - 6, s.gpuMax - 3)
        s.heat = heat
        s.fans = (0...1).map { i in
            let rpm: Double = hot ? 7340 - Double(i) * 28 : warm ? 4080 - Double(i) * 35 : 2316 + Double(i) * 186
            return FanReading(id: i, rpm: rpm, target: rpm, minRPM: 2317, maxRPM: 7826, manual: hot || warm)
        }
        s.power = PowerReading(system: hot ? 102 : warm ? 46 : 14, adapterIn: hot ? 86 : warm ? 48 : 15, battery: hot ? -16 : 0,
                               batteryPercent: 80, charging: false, externalConnected: true, adapterWatts: 90)
        s.overdraw = hot ? 16 : nil
        let base = hot ? 0.96 : warm ? 0.5 : 0.08
        s.coreLoads = (0..<18).map { min(1, max(0, base * ($0 >= 12 ? 1.4 : 0.6) + sin(Double($0) * 2.3) * 0.12)) }
        s.gpuLoad = hot ? 0.98 : warm ? 0.56 : 0.12
        s.otherCPU = 21
        s.processes = [
            ("Xcode", "/Applications/Xcode.app", 412, 18.2, 34, false), ("Photos", "/System/Applications/Photos.app", 186, 9.4, 3, true),
            ("Safari", "/System/Volumes/Preboot/Cryptexes/App/System/Applications/Safari.app", 42, 1.8, 14, true), ("Music", "/System/Applications/Music.app", 8.6, 0.4, 2, false),
            ("Mail", "/System/Applications/Mail.app", 5.1, 0.2, 3, false), ("Notes", "/System/Applications/Notes.app", 2.3, 0.1, 1, false),
            ("swift-frontend", nil, 1.9, 0.1, 6, false), ("Calendar", "/System/Applications/Calendar.app", 0.8, 0.0, 1, false),
        ].map { ProcessGroup(id: $0.0, name: $0.0, bundlePath: $0.1, cpu: $0.2, watts: $0.3, processCount: $0.4, usingGPU: $0.5) }
        return s
    }

    static func history(_ heat: Heat) -> [Sample] {
        let end = snapshot(heat), now = Date(timeIntervalSinceReferenceDate: 820_000_000)
        return (0..<150).map { i in
            let t = Double(i) / 149, rise = heat == .cool ? 0 : 1 / (1 + exp(-(t - 0.45) * 16))
            func mix(_ from: Double, _ to: Double, _ noise: Double) -> Double {
                from + (to - from) * rise + (sin(Double(i) * 0.31) + sin(Double(i) * 0.83) * 0.6) * noise
            }
            let load = mix(0.1, min(end.coreLoads[14], 0.97), 0.02)
            return Sample(id: i, date: now.addingTimeInterval(Double(i - 149) * 2), cpu: mix(46, end.cpuMax, 1.2), gpu: mix(43, end.gpuMax, 0.7),
                          rpm: max(0, mix(2320, end.fans[0].rpm, 14)), power: mix(14, end.power.system ?? 0, 1.4),
                          typeLoads: [max(0, load), max(0, mix(0.05, end.coreLoads[3], 0.015))], cpuLoad: max(0, load),
                          gpuLoad: max(0, mix(0.12, end.gpuLoad ?? 0, 0.02)))
        }
    }

    /// Real runs on a 14" M5 Max, 2026-11-01, so the README never shows an invented comparison.
    static let results = [
        StressResult(date: Date(timeIntervalSince1970: 1_793_550_900), mode: .both, seconds: 82, profile: "Balanced", maxTemp: 94,
                     avgPower: 95, maxPower: 95, maxFanRPM: 7583, maxDeficit: 15, cpuStart: 458, cpuEnd: 458 * 0.82, gpuStart: 8200, gpuEnd: 8200 * 0.96),
        StressResult(date: Date(timeIntervalSince1970: 1_793_548_980), mode: .both, seconds: 53, profile: "Performance", maxTemp: 99,
                     avgPower: 99, maxPower: 99, maxFanRPM: 7846, maxDeficit: 17, cpuStart: 458, cpuEnd: 458 * 0.85, gpuStart: 8200, gpuEnd: 8200 * 0.96),
    ]
}
