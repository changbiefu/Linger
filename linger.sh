#!/data/data/com.termux/files/usr/bin/bash
# Linger 0.1.5 — one foreground session owns the server and its log.
umask 077
state="$HOME/Linger/runtime"
conf="$HOME/Linger/config"
mkdir -p "$state" "$conf" || exit 1
for dep in node curl flock; do
    command -v "$dep" >/dev/null || { echo "缺少 $dep，请先安装 nodejs、curl、util-linux。"; exit 1; }
done

load_settings() {
    dir="$HOME/SillyTavern"
    port=8000
    package=''
    auto=on
    [[ ! -f $conf/path ]] || dir=$(<"$conf/path")
    [[ ! -f $conf/port ]] || port=$(<"$conf/port")
    [[ ! -f $conf/package ]] || package=$(<"$conf/package")
    [[ ! -f $conf/auto ]] || auto=$(<"$conf/auto")
    [[ $port =~ ^[1-9][0-9]{0,4}$ ]] && ((port <= 65535)) || return 1
    url="http://127.0.0.1:$port/"
}
valid_package() { [[ $1 =~ ^[a-zA-Z][a-zA-Z0-9_]*(\.[a-zA-Z0-9_]+)+$ ]]; }
valid_dir() {
    [[ -f $1/server.js && -f $1/package.json ]] &&
        grep -Eiq '"name"[[:space:]]*:[[:space:]]*"sillytavern"' "$1/package.json"
}
# PID alone is not identity. Match kernel start time, executable, directory
# and this launch's private random environment marker before each signal.
birth() {
    local info rest
    IFS= read -r info < "/proc/$1/stat" || return 1
    rest=${info##*) }
    local -a fields
    read -ra fields <<< "$rest"
    [[ ${fields[19]} =~ ^[0-9]+$ ]] && echo "${fields[19]}"
}
owned() {
    local item
    [[ -s $state/child ]] && read -r pid stamp tag active_port < "$state/child" || return 1
    [[ $pid =~ ^[1-9][0-9]*$ && $tag =~ ^[a-zA-Z0-9]+$ && $active_port =~ ^[0-9]+$ ]] || return 1
    [[ $(birth "$pid") == "$stamp" && /proc/$pid/exe -ef $(command -v node) &&
       /proc/$pid/cwd -ef "$dir" ]] || return 1
    while IFS= read -r -d '' item; do
        [[ $item == "LINGER_RUN=$tag" ]] && return 0
    done < "/proc/$pid/environ"
    return 1
} 2>/dev/null
busy() { ! flock -n "$state/owner.lock" true; }
ready() {
    local result
    result=$(curl -q --noproxy '*' -fsS --max-time 2 --max-filesize 16384 "${url}csrf-token" 2>/dev/null) &&
        [[ $result =~ \"token\"[[:space:]]*:[[:space:]]*\"[^\"]+\" ]]
}
occupied() {
    local code
    code=$(curl -q --noproxy '*' -s --max-time 1 -o /dev/null -w '%{http_code}' "$url")
    local rc=$?
    [[ $rc != 7 || $code != 000 ]]
}
android_start() {
    output=$(am start "$@" 2>&1) &&
        [[ $output != *Error:* && $output != *Exception* && $output != *denied* &&
           $output != *aborted* && $output != *"does not exist"* && $output != *"unable to resolve"* ]]
}
open_ui() {
    local output
    if valid_package "$package"; then
        echo "Linger · 酒馆已就绪，正在请求打开 WebAPK…"
        # A launcher intent can resume the existing WebAPK without navigating.
        # Fall back only on a reported failure, never after an accepted launch.
        local component="$package/org.chromium.webapk.shell_apk.h2o.H2OOpaqueMainActivity"
        if android_start -a android.intent.action.MAIN -c android.intent.category.LAUNCHER \
                -f 0x10200000 -n "$component" ||
           android_start -a android.intent.action.VIEW -d "$url" -p "$package"; then
            echo "Linger · 已发送打开请求。若未跳转，请点原酒馆图标。"
            return 0
        fi
        printf 'Linger · WebAPK 调用失败：%.240s\n' "$output"
    fi
    echo "Linger · 使用系统浏览器打开 $url"
    termux-open-url "$url" || echo "Linger · 请点桌面的 SillyTavern 图标。"
}
status() {
    if owned; then
        local now elapsed mem
        read -r now _ 2>/dev/null < /proc/uptime || now=0
        elapsed=$(( ${now%.*} - stamp / $(getconf CLK_TCK 2>/dev/null || echo 100) ))
        ((elapsed >= 0)) || elapsed=0
        mem=$(awk '/^VmRSS:/ {print int($2/1024)}' "/proc/$pid/status" 2>/dev/null)
        printf '运行中 · PID %s · %02d:%02d:%02d · RSS %s MB\n' "$pid" "$((elapsed/3600))" "$((elapsed/60%60))" "$((elapsed%60))" "${mem:-?}"
    elif busy; then echo '正在启动、切换或进程身份无法确认'
    elif ready; then echo '已有外部酒馆，仅可打开'
    elif occupied; then echo "端口 $port 被占用或无法确认"
    else echo '未启动'
    fi
}
control() (
    exec 8>"$state/control.lock"
    flock -n 8 || { echo '正在处理另一条命令。'; exit 1; }
    busy && owned || { echo '没有可控制的 Linger 酒馆。外部进程不会被停止。'; exit 1; }
    old=$tag
    [[ ! -f $state/request.$old ]] || { echo '已请求退出，请稍候。'; exit 1; }
    echo "$1" > "$state/request.$old" || exit 1
    if ! owned || [[ $tag != "$old" ]] || ! kill -TERM "$pid"; then
        rm -f "$state/request.$old"
        echo '进程已变化，未发送命令。'
        exit 1
    fi
    echo "已请求$([[ $1 == restart ]] && echo 重启 || echo 停止)，请看原日志窗口。"
)
# Only the owning session starts this helper. It may open a local URL, never
# signal a process. Android may hide /proc entries even for a healthy server.
current_launch() {
    local child_pid started nonce bound_port
    [[ -s $state/child ]] &&
        read -r child_pid started nonce bound_port < "$state/child" &&
        [[ $nonce == "$1" && $bound_port == "$port" && ! -f $state/request.$1 ]]
}
wait_ui() {
    local token=$1 deadline=$((SECONDS+90))
    echo 'Linger · 等待酒馆就绪…'
    while (( SECONDS < deadline )); do
        if current_launch "$token" && ready; then
            current_launch "$token" || return
            open_ui
            return
        fi
        sleep 1
    done
    echo 'Linger · 90 秒内未确认就绪，请检查日志或手动打开。'
}
serve() (
    exec 9>"$state/owner.lock" || exit 1
    if ! flock -n 9; then
        if ready; then open_ui; else echo '已有启动任务，请看原日志窗口。'; fi
        exit
    fi
    if owned; then echo '发现存活进程，拒绝重复启动。'; exit 1; fi
    if ready; then echo '检测到已有服务，直接打开。'; open_ui; exit; fi
    valid_dir "$dir" || { echo "找不到酒馆，请在设置中检查 $dir"; exit 1; }
    cd "$dir" || exit 1
    trap 'interrupted=1' INT
    while :; do
        if occupied; then echo "端口 $port 已占用或不可用，取消启动。"; exit 1; fi
        token=$(node -p "require('crypto').randomBytes(16).toString('hex')") || exit 1
        interrupted=0
        helper=''
        echo "Linger · $url   Ctrl+C 停止 · 新会话可重启"
        if [[ $auto == on || $1 == quick ]]; then
            wait_ui "$token" 9>&- <&0 &
            helper=$!
        else
            echo 'Linger · 自动打开已关闭，可在菜单 6 → 4 开启。'
        fi
        # Synchronous exec keeps node in the terminal foreground process group.
        (
            id=$BASHPID
            born=$(birth "$id") || exit 1
            printf '%s %s %s %s\n' "$id" "$born" "$token" "$port" > "$state/child.tmp" &&
                mv "$state/child.tmp" "$state/child" || exit 1
            export LINGER_RUN=$token
            exec node --max-old-space-size=4096 server.js --port "$port" --browserLaunchEnabled=false
        )
        rc=$?
        if [[ $helper ]]; then kill "$helper" 2>/dev/null; wait "$helper" 2>/dev/null; fi
        rm -f "$state/child"
        action=''
        [[ ! -f $state/request.$token ]] || action=$(<"$state/request.$token")
        rm -f "$state/request.$token"
        if [[ $action == restart && $interrupted == 0 ]]; then continue; fi
        if ((rc != 0 && !interrupted)) && [[ ! $action ]]; then echo "酒馆退出，状态码 $rc，请查看上方日志。"; fi
        break
    done
)
settings() {
    local opt v
    printf '1 目录 %s\n2 端口 %s\n3 WebAPK %s\n4 菜单启动后自动打开 %s\n0 返回\n' "$dir" "$port" "${package:-默认浏览器}" "$auto"
    read -rp '设置 › ' opt || return
    case $opt in
        1|2) if busy || owned; then echo '请先停止酒馆。'; return; fi ;;
    esac
    case $opt in
        1) read -rp '完整路径 › ' v && [[ $v == /* ]] && valid_dir "$v" && echo "$v" > "$conf/path" || echo '无效的酒馆目录。' ;;
        2) read -rp '端口 1–65535 › ' v && [[ $v =~ ^[1-9][0-9]{0,4}$ ]] && ((v<=65535)) && echo "$v" > "$conf/port" || echo '端口无效。' ;;
        3) read -rp '包名（留空改用浏览器）› ' v || return
           if [[ -z $v ]] || valid_package "$v"; then echo "$v" > "$conf/package"; else echo '包名无效。'; fi ;;
        4) if [[ $auto == on ]]; then echo off; else echo on; fi > "$conf/auto" ;;
    esac
}
# Version checks only run from interactive menus. Never source downloaded metadata.
version=0.1.5
installer=https://raw.githubusercontent.com/changbiefu/Linger/main/install.sh
release=https://raw.githubusercontent.com/SillyTavern/SillyTavern/release/package.json
semver='^(0|[1-9][0-9]{0,7})\.(0|[1-9][0-9]{0,7})\.(0|[1-9][0-9]{0,7})$'
newer() {
    local a b c x y z
    [[ $1 =~ $semver && $2 =~ $semver ]] || return 1
    IFS=. read -r a b c <<< "$1"
    IFS=. read -r x y z <<< "$2"
    ((a>x || (a==x && (b>y || (b==y && c>z)))))
}
st_version() {
    node -e 'try {const p=JSON.parse(require("fs").readFileSync(0,"utf8")); if(p.name==="sillytavern") console.log(p.version)} catch {}'
}
installer_version() {
    awk -F' ' '/正在下载 Linger / {print $4;exit}'
}
download() {
    curl -qfsSL --proto '=https' --connect-timeout 5 --max-time 15 --max-filesize 1048576 "$1" -o "$2"
}
cache_version() {
    [[ $2 =~ $semver ]] && printf '%s\n' "$2" > "$state/$1.tmp.$BASHPID" &&
        mv "$state/$1.tmp.$BASHPID" "$state/$1.latest"
}
check_versions() (
    exec 7>"$state/check.lock" || exit 1
    flock -w 32 7 || { echo '检查尚未结束，请稍后重试。'; exit 1; }
    now=$(date +%s)
    if [[ $1 == auto && -s $state/checked ]]; then
        last=$(<"$state/checked")
        if [[ $last =~ ^[0-9]{1,11}$ ]] && ((now>=last && now-last<259200)); then exit; fi
    fi
    tmp=$(mktemp "$state/check.XXXXXXXX") || exit 1
    trap 'rm -f "$tmp"' EXIT
    ok=1
    if download "$installer" "$tmp" && cache_version linger "$(installer_version < "$tmp")"; then
        echo 'Linger 检查完成。'
    else echo 'Linger 检查失败，保留上次结果。'; ok=0; fi
    if download "$release" "$tmp" && cache_version st "$(st_version < "$tmp")"; then
        echo '酒馆检查完成。'
    else echo '酒馆检查失败，保留上次结果。'; ok=0; fi
    if ((ok)); then echo "$now" > "$state/checked"; fi
)
show_version() {
    local latest
    printf '  %-12s %s' "$1" "$2"
    if [[ -f $state/$3.latest ]]; then
        latest=$(<"$state/$3.latest")
        if newer "$latest" "$2"; then printf ' → %s' "$latest"; fi
    fi
    printf '\n'
}
versions() {
    local current
    if [[ -f $dir/package.json ]]; then current=$(st_version < "$dir/package.json"); fi
    [[ $current =~ $semver ]] || current=未知
    show_version Linger "$version" linger
    show_version SillyTavern "$current" st
}
update_linger() (
    if [[ -f $HOME/Linger/linger.sh ]] && ! grep -Fxq "version=$version" "$HOME/Linger/linger.sh"; then
        echo "当前菜单已过期，请新建会话。"; exit 1
    fi
    tmp=$(mktemp "$state/install.XXXXXXXX") || exit 1
    trap 'rm -f "$tmp"' EXIT
    download "$installer" "$tmp" && bash -n "$tmp" || { echo '安装器下载失败或不完整。'; exit 1; }
    latest=$(installer_version < "$tmp")
    cache_version linger "$latest" || { echo '无法识别安装器版本。'; exit 1; }
    newer "$latest" "$version" || { echo 'Linger 无需更新。'; exit 1; }
    read -rp "Linger $version → $latest，确认更新？[y/N] " answer
    [[ $answer == [yY] ]] || exit 1
    bash "$tmp" || { echo 'Linger 更新未完成。'; exit 1; }
)
update_st() (
    exec 9>"$state/owner.lock" || exit 1
    flock -n 9 && ! owned && ! occupied || { echo '请先停止酒馆并确认端口空闲。'; exit 1; }
    valid_dir "$dir" && cd "$dir" || { echo '请在设置中检查酒馆目录。'; exit 1; }
    command -v git >/dev/null && command -v npm >/dev/null || { echo '缺少 git 或 npm。'; exit 1; }
    [[ -d .git && $(git branch --show-current) == release ]] ||
        { echo '仅支持 Git 安装的 release 分支，未切换分支。'; exit 1; }
    origin=$(git remote get-url origin)
    [[ ${origin%.git} == https://github.com/SillyTavern/SillyTavern ]] ||
        { echo '仓库来源与酒馆官方 HTTPS 地址不符，已取消。'; exit 1; }
    before=$(git rev-parse HEAD) || exit 1
    changes=$(git status --porcelain --untracked-files=normal) || exit 1
    if [[ $changes ]]; then
        echo '酒馆目录有本地改动，未覆盖。请先核对以下文件：'
        printf '%s\n' "$changes" | head -10
        exit 1
    fi
    if [[ -f $state/npm-pending && $(<"$state/npm-pending") == "$before" ]]; then
        echo '上次依赖安装未完成，正在重试。'
    else
        echo '正在检查官方 release 分支…'
        GIT_TERMINAL_PROMPT=0 git fetch --no-tags origin refs/heads/release || { echo '下载失败，未更新。'; exit 1; }
        target=$(git rev-parse --verify FETCH_HEAD) || exit 1
        git merge-base --is-ancestor "$before" "$target" || { echo '分支历史有差异，未覆盖本地版本。'; exit 1; }
        old=$(st_version < package.json)
        next=$(git show "$target:package.json" | st_version)
        [[ $old =~ $semver && $next =~ $semver ]] && ! newer "$old" "$next" ||
            { echo '版本不匹配，已取消。'; exit 1; }
        cache_version st "$next"
        [[ $target != "$before" ]] || { echo '酒馆无需更新。'; exit; }
        echo "SillyTavern $old → $next（${before:0:7} → ${target:0:7}）"
        echo '1 备份默认 data 和 config.yaml 后更新   2 直接更新'
        read -rp '其他键取消 › ' answer || exit 1
        case $answer in
            1)
                [[ -d data && ! -L data && -f config.yaml && ! -L config.yaml ]] ||
                    { echo '默认数据或配置缺失或为链接，已取消。'; exit 1; }
                mkdir -p "$HOME/Linger/backups" || exit 1
                archive=$(mktemp "$HOME/Linger/backups/st-XXXXXXXX.tar.gz") || exit 1
                tar -czf "$archive" data config.yaml || { rm -f "$archive"; echo '备份失败，未更新。'; exit 1; }
                echo "已备份到 $archive" ;;
            2) ;;
            *) exit 1 ;;
        esac
        [[ $(git rev-parse HEAD) == "$before" && $(git branch --show-current) == release ]] &&
            changes=$(git status --porcelain) && [[ -z $changes ]] && ! occupied ||
            { echo '目录或服务状态已变化，已取消。'; exit 1; }
        echo "$target" > "$state/npm-pending" || exit 1
        git merge --ff-only --no-overwrite-ignore "$target" || { echo '源码更新未完成。'; exit 1; }
    fi
    npm install --no-save --no-audit --no-fund ||
        { echo '源码已更新，依赖未装完。请再次选择更新酒馆。'; exit 1; }
    rm -f "$state/npm-pending"
    echo "酒馆更新完成 · $(st_version < package.json)"
)
updates() {
    local opt
    while :; do
        printf '\n  更新管理\n'
        versions
        printf '\n  1  检查更新     2  更新酒馆\n  3  更新 Linger  0  返回\n'
        read -rp '更新 › ' opt || return
        case $opt in
            1) echo '正在联网检查…'; check_versions manual ;;
            2|3)
                if busy || owned || occupied; then echo '请先停止酒馆并确认端口空闲。'; continue; fi
                if [[ $opt == 2 ]]; then update_st
                elif update_linger; then exec bash "$HOME/Linger/linger.sh" menu; fi ;;
            0) return ;;
        esac
    done
}
menu() {
    local choice
    check_versions auto </dev/null >/dev/null 2>&1 &
    while load_settings; do
        printf '\n\033[36m  L I N G E R\033[0m\n'
        versions
        printf '  '
        status
        printf '\n  1  启动酒馆     2  停止\n  3  重启         4  刷新状态\n  5  打开酒馆     6  设置\n  7  更新管理     0  返回命令行\n\n'
        read -rp '  › ' choice || return 0
        case $choice in
            1) serve start ;;
            2) control stop ;;
            3) control restart ;;
            4) continue ;;
            5) if ready; then open_ui; else echo '酒馆尚未就绪。'; fi ;;
            6) settings ;;
            7) updates ;;
            0) return 0 ;;
        esac
    done
}
load_settings || { echo "请检查 $conf/port"; exit 1; }
case ${1:-menu} in
    menu) menu ;;
    start|quick) serve "$1" ;;
    stop|restart) control "$1" ;;
    status) status ;;
    *) echo '用法：bash linger.sh [menu|start|quick|stop|restart|status]'; exit 2 ;;
esac
