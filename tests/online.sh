#!/usr/bin/env bash
# Network smoke test. Isolate the installer from the real home directory.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
export HOME="$work"
entry=${1:-install.sh}
bash "$entry" org.chromium.webapk.demo
base="$HOME/Linger"
cmp "$base/linger.sh" linger.sh
cmp "$base/setup.cjs" setup.cjs
cp "$HOME/.bashrc" "$work/initial"
echo 8301 > "$HOME/Linger/config/port"
bash "$entry"
cmp "$HOME/.bashrc" "$work/initial"
grep -qx org.chromium.webapk.demo "$HOME/Linger/config/package"
grep -qx 8301 "$HOME/Linger/config/port"
node "$base/setup.cjs" undo
test ! -e "$HOME/.bashrc"
echo 'PASS: clean install, update, preferences and restore'
