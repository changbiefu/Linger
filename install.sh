#!/data/data/com.termux/files/usr/bin/bash
# Publish a new version by pointing this manifest at a tested source commit
# and refreshing both digests. Never include a personal WebAPK identifier.
install_linger() (
    set -eu
    umask 077
    local rev=b25de90900371893ea526e7a51dbc46bbffc2751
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
    echo '正在下载 Linger 0.1.4 …'
    for name in linger.sh setup.cjs; do
        curl -qfsSL --proto '=https' --connect-timeout 12 --max-time 60 --retry 2 "$origin/$name" -o "$name"
    done
    sha256sum -c <<'CHECKSUMS'
78f2cf12aa20916320253af59e222a5fe0982055c1b800a6faa4f7a18f30f257  linger.sh
db2bedc449fb55d7c83e8f94c2e2ecb835b730056556a1ddc0601ee58fd6cd99  setup.cjs
CHECKSUMS
    LINGER_WEBAPK="${1:-}" node setup.cjs
)
# A partial download must not start installation.
install_linger "$@"
