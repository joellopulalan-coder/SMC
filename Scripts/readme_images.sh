#!/bin/sh
# Redraws the README images, in English (docs/images) and Dutch (docs/images/nl). Opens no window.
set -eu
cd "$(dirname "$0")/.."
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

save() { sips -Z "$3" -s format jpeg -s formatOptions 88 "$1" --out "$2" >/dev/null; }

for lang in en nl; do
    Scripts/render.sh "$WORK/$lang" "$lang" >/dev/null &
done
wait
for lang in en nl; do
    from="$WORK/$lang"
    to=docs/images
    [ "$lang" = en ] || to="docs/images/$lang"
    mkdir -p "$to"
    save "$from/dashboard-overview.png" "$to/dashboard.jpg" 1800
    save "$from/dashboard-activity.png" "$to/activity.jpg" 1600
    save "$from/dashboard-fans.png" "$to/profile.jpg" 1600
    save "$from/dashboard-test.png" "$to/stress.jpg" 1600
    save "$from/dashboard-settings.png" "$to/settings.jpg" 1600
    save "$from/menu-cool.png" "$to/menu-cool.jpg" 912
    save "$from/menu-warm.png" "$to/menu-warm.jpg" 912
    save "$from/menu-hot.png" "$to/menu-hot.jpg" 1204
    # Only the Load card
    sips -c 744 1048 --cropOffset 516 30 "$from/dashboard-overview.png" --out "$from/load.png" >/dev/null
    save "$from/load.png" "$to/load.jpg" 1048
done
echo "README images updated"
