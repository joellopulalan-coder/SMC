# Changelog

All notable changes to SMC Fan are listed here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses [semantic versioning](https://semver.org/).

## [Unreleased]

## [1.5.0] - 2026-12-31

### Added

- German, French and Spanish translations. They haven't been checked by native speakers yet; corrections are welcome.

### Changed

- On a Mac without fans, such as the MacBook Air, the app now leaves out the profiles, the Fans tab and the request to install the service. What remains is watching temperature, load, power and activity, and the stress test.
- The orange notice in the dashboard also has a button when the service has stopped, and says why installing failed.
- On a Mac without a battery, the app no longer says it runs on battery without an adapter.
- A stress test with an end keeps the Mac awake; any test stops when the Mac goes to sleep instead of resuming by itself afterwards.
- Orange and red figures are darker in light mode, so they are easier to read.
- VoiceOver names the point and the unit of each curve slider and moves it one step at a time, and skips the separate core bars.

### Fixed

- Stress test results say **macOS** when the service wasn't running, instead of the chosen profile.
- After sleep, the charts start over instead of squeezing all readings into the edges.
- **Activity** also shows programs that start many short processes, such as a compiler.
- When a profile can't be saved, the message appears below the profile buttons and says what to do.
- The installed service no longer keeps the "downloaded" mark, with which macOS may refuse to start it.
- M3 and M4 Macs, based on reports from other projects and **not tested on such a Mac yet**:
  - The app no longer says SMC Fan controls the fans while macOS does (mode 3), and the service no longer reports a failure when it hands them back.
  - After sleep, the service unlocks the fans again. If the Mac keeps refusing, it leaves them to macOS and tries again a minute later.
- If the Mac accepts manual mode but keeps refusing the speed, the service gives that fan back to macOS instead of leaving it at its old speed.
- CPU and GPU sensors of cores that were asleep when the app or service started are no longer ignored. On some Macs the service could react to heat too late because of that.

### Security

- The install script no longer writes a file in the settings folder of the user. The service uses its built-in default until the app saves a profile.

## [1.4.0] - 2026-12-31

### Added

- Update check: SMC Fan can tell you when there is a new version, in the dashboard and the menu bar panel. Off by default; turn it on under **Settings**, or click **Check now**. It only tells you; downloading is up to you.
- Tests for the fan curve, the config file and the update check, run by CI and `Scripts/test.sh`.

### Fixed

- The background service could miss a change made within the same second as the previous one, for example the last bit of dragging a curve slider or two quick profile switches. The fans then kept following the older setting until the next change.
- The background service ignores values in its config file that aren't finite numbers (`nan`, `inf`), which could reach the fan speed calculation.
- When the SMC refuses to hand the fans back to macOS, the background service now keeps trying instead of leaving them at their last speed, also while it is being stopped.
- The background service only reads its config file if it is a normal, small file. A device or pipe in its place could keep it from handing back the fans.

### Changed

- The app no longer redraws its views every 3 seconds when nothing about the background service changed.

## [1.3.0] - 2026-12-31

### Changed

- New design. The main card takes on the color of the heat (blue, orange, red), like the cover color of a music popup, and shows the fan speed as a waving bar. Liquid Glass on macOS 26 and later, a regular material on macOS 15.
- The dashboard has five tabs instead of one long page: Overview, Activity, Fans, Test and Settings. The content keeps a readable width on large displays and uses two columns when there is room.
- The fan profiles are one click away on the main card, in the menu bar panel and in the dashboard.
- Longer explanations moved behind small info marks.
- Lighter: the time charts are drawn in one go instead of with Swift Charts, and nothing animates between two readings. With the dashboard open the app uses about 55 MB instead of 200 MB.

### Fixed

- The load chart no longer starts with a false jump from 0%.

### Added

- `Scripts/render.sh` draws every screen to PNG files with made-up readings, without opening a window, and `Scripts/readme_images.sh` redraws the README images with it.
- The Dutch README is now as complete as the English one, with Dutch screenshots.

## [1.2.0] - 2026-11-08

### Added

- Activity list in the dashboard: which apps and processes the CPU load comes from, with power per app and a marker for apps using the GPU; sortable by CPU, power or GPU. Helper processes are grouped under their app, and copies of the same program form one row.
- "Other system processes" row for the CPU used by processes that can't be inspected without root.
- CPU and GPU sparklines in the menu bar.

### Changed

- The GPU row explains that the driver's figure is the share of time the GPU had work, not how much of its power is used. On a 6K 120 Hz display, drawing the desktop alone keeps it "busy" ~70% of the time at low power.

## [1.1.0] - 2026-11-02

### Added

- Per-core load in the dashboard: one bar per CPU core, grouped by core type (Super, Performance, Efficiency — whatever the chip has) and cluster, plus GPU utilization and a load-history chart.
- The core layout is read from macOS (`hw.perflevelN` and the device tree), so it works on every M-series chip without hard-coding.
- A per-core load strip in the menu bar panel.
- CPU load and GPU load as menu bar readouts.

## [1.0.1] - 2026-11-01

### Fixed

- The CPU / GPU / CPU + GPU selector in the stress test no longer jumps out of its frame while a test runs. The segments now always have equal widths.

## [1.0.0] - 2026-11-01

The first public release.

### Added

- Fan control for Apple Silicon MacBooks through a root LaunchDaemon (`smcfand`) with five profiles: macOS, Balanced, Performance, Maximum and Custom.
- Custom fan curve editor with takeover threshold, three curve points and a live preview.
- Hysteresis, temperature smoothing and a smooth ramp-down to minimum speed after a load.
- Dashboard with CPU/GPU temperatures, fan speeds, power and 5 minutes of history.
- Power monitoring: system power, adapter input and rating, battery percentage and charge/discharge rate.
- Adapter shortfall warning when the Mac draws more than the adapter delivers.
- Configurable menu bar item: temperature, fan speed, profile icon, power draw, charging/discharging, battery percentage.
- Stress test and benchmark for CPU, GPU or both, with GFLOPS/TFLOPS scores, thermal-throttling percentage and a results history.
- `smcfan` command-line tool: `status`, `keys`, `run`, `daemon`, `auto`, `version`.
- English and Dutch localization.
- Experimental support for the `F*Md` fan mode key and `Ftst` unlock used by M1–M4 Macs.

### Performance

- About 1% CPU and 50 MB with only the menu bar visible; the background service uses about 0.2% CPU and under 2 MB.

[Unreleased]: https://github.com/joellopulalan-coder/SMC/compare/v1.5.0...HEAD
[1.5.0]: https://github.com/joellopulalan-coder/SMC/compare/v1.4.0...v1.5.0
[1.4.0]: https://github.com/joellopulalan-coder/SMC/compare/v1.3.0...v1.4.0
[1.3.0]: https://github.com/joellopulalan-coder/SMC/compare/v1.2.0...v1.3.0
[1.2.0]: https://github.com/joellopulalan-coder/SMC/compare/v1.1.0...v1.2.0
[1.1.0]: https://github.com/joellopulalan-coder/SMC/compare/v1.0.1...v1.1.0
[1.0.1]: https://github.com/joellopulalan-coder/SMC/compare/v1.0.0...v1.0.1
[1.0.0]: https://github.com/joellopulalan-coder/SMC/releases/tag/v1.0.0
