#!/data/data/com.termux/files/usr/bin/bash
# Publish a new version by pointing this manifest at a tested source commit
# and refreshing both digests. Never include a personal WebAPK identifier.
install_linger() (
    set -eu
    umask 077
    local rev=495249a73819c2e29f9b61bcf375415d58a18d02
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
    echo '正在下载 Linger 0.1.0 …'
    for name in linger.sh setup.cjs; do
        curl -qfsSL --proto '=https' --connect-timeout 12 --max-time 60 --retry 2 "$origin/$name" -o "$name"
    done
    sha256sum -c <<'CHECKSUMS'
fa88c2527dc244207040b9b2929ad0583dd7b85dd6e309a4626028ff37aa7880  linger.sh
e869a7ce973c30371d01b1f884b2a3d3e52a08018f90c87fe6e724af57526743  setup.cjs
CHECKSUMS
    LINGER_WEBAPK="${1:-}" node setup.cjs
)
# A partial download must not start installation.
install_linger "$@"
