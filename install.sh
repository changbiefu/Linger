#!/data/data/com.termux/files/usr/bin/bash
# Publish a new version by pointing this manifest at a tested source commit
# and refreshing both digests. Never include a personal WebAPK identifier.
install_linger() (
    set -eu
    umask 077
    local rev=41c3ae59ccda7d85c3f16e868117b4c5960a3926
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
    echo '正在下载 Linger 0.1.3 …'
    for name in linger.sh setup.cjs; do
        curl -qfsSL --proto '=https' --connect-timeout 12 --max-time 60 --retry 2 "$origin/$name" -o "$name"
    done
    sha256sum -c <<'CHECKSUMS'
60fa66e751543fa855535e552e1dd87679ea40c7674b9dea9e43a34d2da23c79  linger.sh
1412718eafadbcdc4602136f9853d76ecbd5ec0ddcc06bb7989eded0e4eaf980  setup.cjs
CHECKSUMS
    LINGER_WEBAPK="${1:-}" node setup.cjs
)
# A partial download must not start installation.
install_linger "$@"
