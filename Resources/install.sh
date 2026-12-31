#!/bin/sh
# Installs the smcfan daemon as a LaunchDaemon. The app runs this as root.
#   install.sh <path to smcfand> <user name>
set -eu

SRC="$1"
OWNER="$2"
LABEL=local.smcfan
HELPER=/Library/PrivilegedHelperTools/smcfand
CONF_DIR="/Library/Application Support/SMCFan"
PLIST="/Library/LaunchDaemons/$LABEL.plist"

launchctl bootout "system/$LABEL" 2>/dev/null || true

install -d -m 755 -o root -g wheel /Library/PrivilegedHelperTools
install -m 755 -o root -g wheel "$SRC" "$HELPER"
# install also copies the "downloaded" mark, with which macOS may refuse to start the service.
xattr -d com.apple.quarantine "$HELPER" 2>/dev/null || true

# The app (running as the user) writes the profile; the daemon only reads it, and uses its default until
# then. Don't write in this folder here: root would follow a link that the user put in it.
install -d -m 755 -o "$OWNER" -g staff "$CONF_DIR"

cat > "$PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key><string>$LABEL</string>
    <key>ProgramArguments</key>
    <array>
        <string>$HELPER</string>
        <string>daemon</string>
        <string>$CONF_DIR/config</string>
    </array>
    <key>RunAtLoad</key><true/>
    <key>KeepAlive</key><true/>
    <key>ThrottleInterval</key><integer>10</integer>
    <key>StandardErrorPath</key><string>/var/log/smcfan.log</string>
</dict>
</plist>
PLIST
chown root:wheel "$PLIST"
chmod 644 "$PLIST"

launchctl bootstrap system "$PLIST"
