#!/data/data/com.termux/files/usr/bin/bash
# Publish a new version by pointing this manifest at a tested source commit
# and refreshing both digests. Never include a personal WebAPK identifier.
install_linger() (
    set -eu
    umask 077
    local rev=d2d8ba9f9bc0bfb0dcf78d62edb209585d64899a
    local origin="https://raw.githubusercontent.com/changbiefu/Linger/$rev"
    local stage name
    for name in node curl flock awk grep sha256sum; do
        command -v "$name" >/dev/null || {
            echo "缺少 $name，请检查 Termux 依赖（flock 来自 util-linux）。" >&2
            exit 1
        }
    done
    stage=$(mktemp -d "$HOME/.linger-update.XXXXXXXX")
    trap 'rm -rf -- "$stage"' EXIT
    cd "$stage"
    echo '正在下载 Linger 0.1.5 …'
    for name in linger.sh setup.cjs; do
        curl -qfsSL --proto '=https' --connect-timeout 12 --max-time 60 --retry 2 "$origin/$name" -o "$name"
    done
    sha256sum -c <<'CHECKSUMS'
80732c8bfa66e7bb5c3ff2d68b1518c3ecb14baea95b4628d3c28ae28411a4e9  linger.sh
e33e22d4818bc283079e589025170a521b9dc31a5d4d127e4c069cd2ccc54788  setup.cjs
CHECKSUMS
    LINGER_WEBAPK="${1:-}" node setup.cjs
)
# A partial download must not start installation.
install_linger "$@"
