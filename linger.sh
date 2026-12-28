#!/data/data/com.termux/files/usr/bin/bash
# Linger 0.1.3 — one foreground session owns the server and its log.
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
open_ui() {
    local output
    if valid_package "$package"; then
        echo "Linger · 酒馆已就绪，正在请求打开 WebAPK…"
        if output=$(am start -a android.intent.action.VIEW -d "$url" -p "$package" 2>&1) &&
           [[ $output != *Error:* && $output != *Exception* && $output != *denied* && $output != *aborted* ]]; then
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
menu() {
    local choice
    while load_settings; do
        printf '\n\033[36m  L I N G E R   ·   0.1.3\033[0m\n  '
        status
        printf '\n  1  启动酒馆     2  停止\n  3  重启         4  刷新状态\n  5  打开酒馆     6  设置\n  0  返回命令行\n\n'
        read -rp '  › ' choice || return 0
        case $choice in
            1) serve start ;;
            2) control stop ;;
            3) control restart ;;
            4) continue ;;
            5) if ready; then open_ui; else echo '酒馆尚未就绪。'; fi ;;
            6) settings ;;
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
