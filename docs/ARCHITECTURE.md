# Architecture

SMC Fan is a small project on purpose: a C core, a C daemon and a SwiftUI app, built with one shell script and no package manager. This document explains how the pieces fit together and why they're built the way they are.

## Repository layout

```text
App/          SwiftUI menu bar app and dashboard
Core/         C: SMC access (smc.c) and the CPU stress engine (stress.c)
Daemon/       C: smcfan, the command-line tool that is also the root daemon
Resources/    Info.plist, install/uninstall scripts, bridging header, translations (*.lproj)
Tests/        tests for the daemon and the update check (Scripts/test.sh)
Scripts/      icon generator, packaging, localization check, screen renderer, README images
docs/         this documentation and the README images
build.sh      builds everything into build/
```

## Components

### Core/smc.c — talking to the SMC

The System Management Controller is reached through the IOKit user client of the `AppleSMC` service, with `IOConnectCallStructMethod` (selector 2) and an 80-byte parameter struct. Four commands are used:

| Command | Value | Purpose |
|---|---|---|
| read key info | 9 | size and type of a key |
| read bytes | 5 | read a key's value |
| write bytes | 6 | write a key's value (root only) |
| key at index | 8 | enumerate all keys |

Key info never changes at runtime, so it is cached in a small open-addressing hash table (1024 slots). That halves the number of kernel calls per reading, which matters because the app reads ~110 temperature sensors per cycle. The cache is not thread-safe: both the app and the daemon use the SMC from a single thread or serial queue.

`smc_to_double` decodes the numeric types found on Apple Silicon: `flt ` (little-endian float — most sensors, fans and power), `ui8 `, `ui16`, `ui32`, `flag`, and the older fixed-point `sp78` and `fpe2`.

### Daemon/smcfan.c — the control loop

One binary, several roles: `status` and `keys` for anyone, and `run`, `daemon` and `auto` for root. The control loop:

1. **Start**: take an exclusive `flock` on `/var/run/smcfan.lock` (a refused second instance exits without touching the fans), then hand all fans back to macOS to start from a known state.
2. **Every 2 seconds**:
   - reload the config file if it was replaced or changed (inode, size and modification time in nanoseconds: while a slider moves, the app saves several times a second);
   - read all CPU (`Tp*`) and GPU (`Tg*`) sensors and take the hottest;
   - smooth it with an exponential moving average (factor 0.3);
   - decide: take over at or above `takeover`, keep control until below `release` (hysteresis), always for `max`, never for `off`;
   - when in control, set manual mode and the target speed for every fan — every cycle, because the SMC may fall back to automatic after sleep.
   - when it no longer wants control, hand the fans back, and try again next round if the SMC refuses.
3. **Stop** (SIGTERM from launchd, SIGINT, SIGHUP): hand the fans back to macOS *before* closing the SMC connection.

The fan percentage comes from the curve:

- above the first point: linear interpolation between the points;
- between `release` and the first point: a linear ramp from 0% to the first point's percentage, so the fans settle gradually after a load;
- 0% means the fan's minimum speed (`F*Mn`), 100% its maximum (`F*Mx`).

On M5-generation Macs manual mode is `F*md`; earlier Apple Silicon uses `F*Md` and may require `Ftst = 1` before it accepts manual mode. The daemon detects which keys exist and only sets `Ftst` if a mode write is refused. It resets `Ftst` when releasing the fans.

### Config file

`/Library/Application Support/SMCFan/config` is owned by the user (so the app can write it without a password) and read by the root daemon. One setting per line; unknown lines and values that aren't finite numbers are ignored:

```text
profile=balanced      for humans and the app; ignored by the daemon
mode=curve            off | curve | max
takeover=65
release=60
point=65:30           temperature (°C) : percentage
point=75:60
point=85:100
```

The app writes it atomically (write to a temporary file, then rename), so the daemon never reads a half-written file.

### The app

| File | Role |
|---|---|
| `SMCFanApp.swift` | App entry, the dashboard `Window` and the `MenuBarExtra`, the menu bar label, formatting helpers |
| `SensorMonitor.swift` | Reads SMC sensors and battery data on a background queue and publishes one snapshot per cycle |
| `SettingsStore.swift` | Profiles, curves, and writing the config file |
| `CoreLoad.swift` | CPU topology (core types and clusters), per-core load and GPU utilization |
| `ProcessMonitor.swift` | Per-process CPU and energy, grouped per app, and which apps use the GPU |
| `HelperManager.swift` | Installs/updates/removes the daemon and detects whether it runs (by testing its lock) |
| `UpdateChecker.swift` | Asks GitHub for the newest version; off by default |
| `StressTest.swift` | CPU and GPU load, scores, results |
| `Theme.swift`, `NowCard.swift` | The look: heat colors, glass, cards, buttons, bars; and the main card |
| `DashboardView.swift`, `*Tab.swift` | The dashboard window and its five tabs |
| `HistoryChart.swift` | The lines over the last minutes |
| `DashboardWindow.swift` | Tracks whether the dashboard is really visible |
| `MenuBarView.swift` | The menu bar panel |
| `Localization.swift` | `tr()`, the single entry point for translated strings |

**Installing the daemon.** `HelperManager` runs `Resources/install.sh` as root through `NSAppleScript`'s `do shell script … with administrator privileges`, which shows the standard password prompt. The script copies the bundled `smcfand` to `/Library/PrivilegedHelperTools`, creates the config directory owned by the user, writes the LaunchDaemon plist and bootstraps it. `SMAppService` daemons were not used because they require a Developer ID–signed app.

**Detecting updates.** The app compares its bundled `smcfand` byte-for-byte with the installed one and offers **Update** when they differ.

**New versions.** `UpdateChecker` is the only code that uses the network. It has no timer: the notice only shows in the dashboard and the menu bar panel, so opening one of those is the moment to check, if the last attempt was more than a day ago.

### The look

One idea carries the design: the main card (`NowCard`) is colored by how hot the chip is, in three steps with 3 °C of slack so it doesn't flicker around a limit (`Heat`). Only that card and the tab bar are glass; everything else is a flat fill, because every glass surface costs GPU time. The glass needs macOS 26 (and its SDK), so `View.glass` falls back to a material. The tint is a fill under the glass: macOS drops `Glass.tint` in windows that aren't active.

The wave in the fan bar stands still on purpose. A moving one would make macOS redraw the window at the display's refresh rate. For the same reason numbers and bars don't animate between two readings; only a click does, and the card when it changes color. `HistoryChart` draws the time charts in one `Canvas`, because Swift Charts took most of the dashboard's CPU time.

`Scripts/render.sh [folder] [language]` draws every screen with made-up readings (compiled with `-DRENDER`), without opening a window. Glass can't be drawn off screen, so it shows the material instead. `Scripts/readme_images.sh` uses it to redraw the README images in both languages.

### Staying lightweight

A menu bar utility runs all day, so every idle cycle counts:

- **One published value per cycle.** `SensorMonitor` publishes a single `Snapshot` instead of many properties, so views re-render once per reading.
- **Only real changes are published.** Assigning a `@Published` property redraws every view that uses it, even with the same value, so `HelperManager` compares first.
- **Adaptive polling.** 5 s when only the menu bar is visible, 2 s with the dashboard open or a stress test running. Timers have a tolerance so macOS can coalesce wake-ups.
- **The dashboard draws nothing while hidden.** SwiftUI keeps a closed `Window` alive, and without this the charts would keep redrawing in the background. `WindowState` tracks the window's visibility (close, occlusion, key status) and swaps the content for `Color.clear` while it isn't visible.
- **Charts are one `Canvas` each.** Together with leaving out implicit animations, that took the open dashboard from 10–19% CPU and 262 MB to 2.4% and 53 MB on the M5 Max. Those animations also ran in the *closed* menu bar panel, which SwiftUI keeps alive as well.
- **The menu bar item only redraws when its text or graphs change.** The label content is `Equatable`; every redraw makes macOS re-render the status item as a bitmap for every display.
- **Battery data is read key by key** with `IORegistryEntryCreateCFProperty` instead of copying the battery's whole property dictionary.
- **Metal is loaded only during a GPU test** and released afterwards.

### Core layout and load

Apple Silicon chips mix core types, and the mix differs per generation: M1–M4 have Performance and Efficiency cores, the M5 has Super and Performance cores, and Ultra chips have more clusters of each. `CPUTopology.read()` works it out at launch without hard-coding chips:

1. **Core types** come from `sysctl`: `hw.nperflevels`, and per level `hw.perflevelN.name` (for example "Super"), `.logicalcpu` and `.cpusperl2`. Level 0 is the fastest.
2. **Which core is which** comes from the device tree (`IODeviceTree:/cpus/cpuN`): every CPU has a `logical-cpu-id`, a `logical-cluster-id` and a `cluster-type` letter — `P` for the fastest cluster type, `M` for the middle one on the M5, `E` for efficiency. Ranked P → M → E, the letters line up with the perflevels; the counts are checked to match.
3. **Fallback**: if the device tree can't be read or doesn't match, cores are assigned by number — macOS numbers the slowest cores first — and split into clusters of `cpusperl2`.

On the 14" M5 Max this yields 6 Super cores (cpu12–17, cluster type `P`) and 12 Performance cores in two clusters (cpu0–11, type `M`).

**Per-core load** comes from `host_processor_info(PROCESSOR_CPU_LOAD_INFO)`: one Mach call returns user/system/idle/nice tick counters for every logical CPU, and load is the non-idle share of the ticks since the previous reading. The processor index equals the `logical-cpu-id`. **GPU utilization** is `Device Utilization %` from the `IOAccelerator` service's `PerformanceStatistics`; the core count is its `gpu-core-count` property.

Both are read on the sensor queue in the same cycle as the temperatures, so they add no timers or wake-ups.

### Activity (per-process load)

`ProcessSampler` runs on the sensor queue, **only while the dashboard is visible**:

1. `proc_listallpids` lists every process; `proc_pid_rusage(RUSAGE_INFO_V6)` gives each one's user + system CPU time (Mach ticks, converted with `mach_timebase_info`) and `ri_energy_nj`. The deltas since the previous reading give CPU % (100% = one core) and watts. One pass over ~900 processes takes 1–2 ms.
2. Without root, `proc_pid_rusage` only works for processes of the same user — about 600 of 900 on a typical Mac. The CPU of the rest is reported as *other system processes*: the sum of the per-core loads minus everything that could be read. (`ps` can see everything because it is setuid root.)
3. Processes are grouped by the **outermost `.app` bundle** in their executable path, so an app's helpers add up under the app; other processes are grouped per executable. Names and paths are cached per pid and start time.
4. **GPU**: every GPU client (`AGXDeviceUserClient`, found by walking the `IOAccelerator` service's children — they can't be matched directly) carries `IOUserClientCreator` (`pid N, name`) and `AppUsage` entries with `lastSubmittedTime` and `accumulatedGPUTime`. Only `lastSubmittedTime` is used, to mark apps that submitted work since the previous reading. `accumulatedGPUTime` was tested and rejected: for a Metal compute loop that Metal's own timestamps showed using ~1,050 ms of GPU time per second, it grew by only ~20 ms per second. The kernel's `task_power_info_v2.gpu_energy.task_gpu_utilisation` stayed at 0 on Apple Silicon.

### Menu bar sparklines

The CPU and GPU sparklines are drawn from the last 16 readings in the history (about 80 s with only the menu bar visible). The fan icon and the graphs are drawn into **one template image** (`MenuBarIcon`) next to the text, because a menu bar label renders an `Image` plus a `Text` reliably; template images are tinted by macOS for light and dark menu bars. Bar heights are quantized to whole points, so the label's `Equatable` check skips redraws when nothing visibly changed.

### Stress test

- **CPU** (`Core/stress.c`): one pthread per active core at `QOS_CLASS_USER_INITIATED`, each computing 16 independent FMA chains so every floating-point unit stays busy. Each thread counts completed blocks in its own cache line; the app turns blocks per second into GFLOPS.
- **GPU** (`App/StressTest.swift`): a Metal compute kernel with four FMA chains per thread over 4M threads, with two command buffers in flight. Completed dispatches per second become TFLOPS.
- **Throttling** is the drop from the average score in seconds 3–10 to the average over the last 20% of the test.

### Adapter shortfall detection

The battery reports voltage and instantaneous current; their product is the battery power (negative while discharging). A shortfall is reported when the adapter is connected, the battery discharges at 1 W or more, **and** the system draws more than the adapter delivers (`PSTR > PDTR`). That last condition filters out the battery briefly helping out at low load. Because the battery current lags a few seconds behind, the reported shortfall is the larger of the battery power and `PSTR − PDTR`. Two readings in a row are needed to show the warning and two to clear it.

## Localization

Every user-facing string goes through `tr("English text", args...)`. The English text is the key; translations live in `Resources/<lang>.lproj/Localizable.strings`. Placeholders are always `%@` with string arguments; translations may reorder them with `%1$@`, `%2$@`.

`Scripts/check_localization.py` finds every `tr(...)` call and fails when a translation is missing or has a different number of placeholders. CI runs it on every push.

## Why no Xcode project?

The project builds with nothing but the Command Line Tools, which keeps it easy to audit and to build. One consequence: the Command Line Tools don't ship the SwiftUI macro plugins, so the code avoids `@State` (it uses small `ObservableObject`s with `@StateObject` instead) and other macro-based APIs such as `@Observable`.
