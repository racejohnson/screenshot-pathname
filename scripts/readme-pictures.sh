#!/bin/zsh
# Redraws the README's pictures in docs/ (panel.png, icon-on.png, icon-off.png) from made-up
# screenshots. Safe to run beside the installed app: this mode watches no folder, copies
# nothing and changes no settings.
set -euo pipefail

ROOT="${0:A:h:h}"
"$ROOT/scripts/build-app.sh" --debug
APP="$ROOT/build/Screenshot Pathname.app"
"$APP/Contents/MacOS/ScreenshotPathname" --readme "$ROOT/docs"
# A debug bundle with the app's own ID, left in build/, is a second copy for Spotlight and
# Launch Services to find.
rm -rf "$APP"
echo "==> Wrote docs/panel.png, docs/icon-on.png and docs/icon-off.png"
