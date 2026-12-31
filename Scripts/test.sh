#!/bin/sh
# Runs the tests: the fan curve and config of the daemon, and the update check.
# Needs no root, touches no fans and uses no network.
set -eu
cd "$(dirname "$0")/.."
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

clang -Wall -Wextra -ICore Tests/daemon_test.c -framework IOKit -o "$WORK/daemon" &
swiftc -parse-as-library -swift-version 5 App/UpdateChecker.swift Tests/UpdateTests.swift -o "$WORK/updates" &
wait
"$WORK/daemon"
"$WORK/updates" "$WORK/settings"
