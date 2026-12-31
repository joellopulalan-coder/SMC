# Contributing to SMC Fan

Thanks for helping out! Hardware reports, translations, bug reports and code are all welcome.

## Hardware reports

SMC Fan was developed on one Mac (14" M5 Max). Reports from other Macs are the most useful contribution right now. Open a [hardware report](https://github.com/joellopulalan-coder/SMC/issues/new?template=hardware_report.yml) and include:

- the output of `sysctl -n hw.model machdep.cpu.brand_string` and `sw_vers`;
- `smcfan keys F` (fan keys) and `smcfan status`;
- whether profiles work: does the main card say "SMC Fan" with a percentage under load, instead of "macOS in control", and what does `/var/log/smcfan.log` say?

See [docs/SMC.md](docs/SMC.md) for what the keys mean.

## Development setup

```bash
xcode-select --install
```
```bash
git clone https://github.com/joellopulalan-coder/SMC.git && cd SMC && ./build.sh
```

`./build.sh install` also copies the app to `/Applications`. After changing anything in `Daemon/` or `Core/smc.c`, the dashboard shows **Update** for the background service; click it to install your new daemon.

You can run the control loop in the foreground while developing:

```bash
sudo launchctl bootout system/local.smcfan
```
```bash
sudo build/smcfan run
```

Press Ctrl-C to stop; the fans go back to macOS. Re-install the service from the app afterwards.

### Tests

```bash
Scripts/test.sh
```

This covers the parts where a mistake matters most: the fan curve and config file of the daemon (`Tests/daemon_test.c`), and the update check (`Tests/UpdateTests.swift`). It takes a few seconds, needs no root, touches no fans and uses no network. CI runs it too. Add a test when you change the control loop.

### Looking at the UI

`Scripts/render.sh [folder] [language]` draws every screen to PNG files with made-up readings, without opening a window — handy for checking a change in light, dark, narrow and any language in ten seconds. Two things it can't show: real Liquid Glass and how the app behaves, so also look at the running app. Run `Scripts/readme_images.sh` when the README images should change.

The shared look lives in `App/Theme.swift`. Keep glass to the main card and the tab bar, don't animate values between readings, and use white instead of `.primary` on the colored card (see [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md#the-look)).

## Code style

- Match the surrounding code: naming, comment density and idioms.
- Comments and identifiers are in English.
- Keep it light. SMC Fan runs all day; every timer, redraw and allocation in the idle path counts. Measure with `top -pid $(pgrep -x SMCFan)` before and after.
- No external dependencies, and the project must keep building with only the Command Line Tools. That rules out SwiftUI macros such as `@State` and `@Observable` (see [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md#why-no-xcode-project)).
- C code compiles warning-free with `-Wall -Wextra`.

## Localization

All user-facing strings go through `tr("English text", args...)`:

```swift
Text(tr("Fan %@", "\(fan.id + 1)"))
```

- The English text is the key. Use `%@` placeholders with `String` arguments only.
- Add the translation to every `Resources/<lang>.lproj/Localizable.strings`. Translations may reorder placeholders with `%1$@`, `%2$@`.
- Run the check, which CI also runs:
  ```bash
  python3 Scripts/check_localization.py
  ```

### Adding a language

1. Copy `Resources/nl.lproj` to `Resources/<code>.lproj` (for example `de.lproj`) and translate both files in it.
2. Add the code to `CFBundleLocalizations` in `Resources/Info.plist`.
3. Run the check, and look for texts that are cut off in `Scripts/render.sh build/screens de`: the tabs, the profile names and the narrow menu bar panel have the least room.
4. Build, and try it with:
   ```bash
   open -n "build/SMC Fan.app" --args -AppleLanguages "(de)"
   ```

`python3 Scripts/check_localization.py --list` prints every key in the source.

## Pull requests

- One topic per PR, with a short description of what and why.
- Run `./build.sh`, `Scripts/test.sh` and `python3 Scripts/check_localization.py`.
- If you touched the fan control: describe how you tested it (which Mac, which profile, what the fans did).
- If you changed the UI: add a screenshot, from `Scripts/render.sh` or the app. Mind that the Activity tab shows which apps you use.
- Add a line to the *Unreleased* section of [CHANGELOG.md](CHANGELOG.md).

## Releasing (maintainers)

1. Update `VERSION` and move the *Unreleased* changelog entries under the new version. Run `Scripts/readme_images.sh`: the Settings image shows the version.
2. Merge that to `main` through a PR with a green build, then tag and push: `git tag -a v1.2.3 -m "SMC Fan 1.2.3" && git push origin v1.2.3`. The tag must match `VERSION`.
3. The release workflow (on `macos-26`, for the Liquid Glass SDK) builds the app, zips it and publishes a GitHub release with the changelog section and checksum.

## Code of conduct

Be kind and constructive. Harassment or personal attacks aren't tolerated; maintainers may remove comments, issues or contributors that don't follow this.
