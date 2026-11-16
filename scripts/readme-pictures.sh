#!/bin/zsh
# Redraws the README's pictures in docs/ (panel.png, icon-on.png, icon-off.png) from made-up
# screenshots. Safe to run beside the installed app: this mode watches no folder, copies
# nothing and changes no settings.
set -euo pipefail

ROOT="${0:A:h:h}"
"$ROOT/scripts/build-app.sh" --debug
"$ROOT/build/Screenshot Pathname.app/Contents/MacOS/ScreenshotPathname" --readme "$ROOT/docs"
echo "==> Wrote docs/panel.png, docs/icon-on.png and docs/icon-off.png"
