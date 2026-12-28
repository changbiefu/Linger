#!/data/data/com.termux/files/usr/bin/bash
# Publish a new version by pointing this manifest at a tested source commit
# and refreshing both digests. Never include a personal WebAPK identifier.
install_linger() (
    set -eu
    umask 077
    local rev=d6744fe0254b2fe0e02a550429450a0bc7977853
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
    echo '正在下载 Linger 0.1.1 …'
    for name in linger.sh setup.cjs; do
        curl -qfsSL --proto '=https' --connect-timeout 12 --max-time 60 --retry 2 "$origin/$name" -o "$name"
    done
    sha256sum -c <<'CHECKSUMS'
06ac222b4b627b4ec54b493f6a971d3e9540a0b02713f79e97b72f00d3f37da2  linger.sh
bdbd5237e5ae9b62f84a5911b3faa717f435fb7a8aa9ab5423a4097dc40373d0  setup.cjs
CHECKSUMS
    LINGER_WEBAPK="${1:-}" node setup.cjs
)
# A partial download must not start installation.
install_linger "$@"
