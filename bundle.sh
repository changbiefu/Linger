#!/usr/bin/env bash
# Build an offline installer. The optional WebAPK identifier stays in this build.
set -eu
cd "$(dirname "$0")"
[[ -z ${1:-} || $1 =~ ^org\.chromium\.webapk\.[a-zA-Z0-9_]+$ ]] || exit 2
cat <<'HEADER'
#!/data/data/com.termux/files/usr/bin/bash
# Linger 0.1.5 · offline Termux installer
set -eu
umask 077
command -v node >/dev/null || { echo "请先安装 Node.js。"; exit 1; }
stage=$(mktemp -d "$HOME/.linger-install.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
cat > "$stage/linger.sh" <<'LINGER_BASH'
HEADER
cat linger.sh
cat <<'MIDDLE'
LINGER_BASH
cat > "$stage/setup.cjs" <<'LINGER_SETUP'
MIDDLE
cat setup.cjs
echo LINGER_SETUP
printf 'LINGER_WEBAPK=%q node "$stage/setup.cjs"\n' "${1:-}"
