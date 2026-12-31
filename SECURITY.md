# Security

## What runs with elevated rights

SMC Fan installs one root process: `/Library/PrivilegedHelperTools/smcfand`, started by launchd from `/Library/LaunchDaemons/local.smcfan.plist`. Both files are owned by root and not writable by other users.

The daemon:

- only **writes** fan keys to the SMC (`F*md`/`F*Md` mode, `F*Tg` target speed, and `Ftst` on older Macs);
- **reads** one config file, `/Library/Application Support/SMCFan/config`, which the logged-in user may write. It must be a regular file of at most 4 KB. Only `mode`, `takeover`, `release` and up to eight `point` lines are recognized; it is read into a fixed-size buffer and parsed with bounded `sscanf` formats. Anything else is ignored, including values that aren't finite numbers;
- opens no network connections and accepts no other input.

The worst a malicious edit of the config file can do is choose fan speeds — something the user can already do through the app. Apple's thermal protection keeps working regardless.

The app runs as the user. It asks for administrator rights only when you click **Install**, **Update**, **Restart** or **Remove**, using the standard macOS password prompt, and only to run the bundled `install.sh` or `uninstall.sh`.

## Network

The daemon never uses the network. The app does so for one thing: the update check, which is **off by default**. When you turn it on, the app asks `https://api.github.com/repos/joellopulalan-coder/SMC/releases/latest` for the newest version, at most once a day and only when you open the dashboard or the menu bar panel. **Check now** and turning the switch on ask right away.

- The request carries no identifier, cookies, app version or macOS version. GitHub does see your IP address, as with any visit.
- From the answer the app uses only the version number, and only if it is a plain one like `1.4.0`. **Download** opens the fixed release page of this repository in your browser. The app never downloads or installs anything itself.

## Downloads

Release builds are ad-hoc signed, not notarized. Every release lists a SHA-256 checksum. If you'd rather not trust a binary, build from source with `./build.sh` — it's one script and a few thousand lines of C and Swift, without dependencies.

## Reporting a vulnerability

Please report security issues privately through [GitHub's private vulnerability reporting](https://github.com/joellopulalan-coder/SMC/security/advisories/new) rather than in a public issue. You can expect a first response within a week.
