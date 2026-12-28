# Linger

为 Termux 设计的轻量级 SillyTavern 启动器。v0.1.5 供已有酒馆的用户试用。

打开新的交互式 Bash 会话进入菜单。桌面快捷方式跳过菜单，前台运行酒馆，等本地服务就绪后打开聊天界面。切回 Termux 即可查看原始日志。Linger 不额外保存日志，不启动管理服务器，只自动查询版本，不自动安装更新。

## 一键安装与更新

已有酒馆的用户先停止酒馆，退出旧菜单，在 Termux 命令行粘贴下面一行。无需 GitHub 登录或共享存储权限。

```bash
curl -qfsSL https://raw.githubusercontent.com/changbiefu/Linger/main/install.sh | bash
```

再次执行同一条命令可安装当前发布的启动器版本，已有的目录、端口、WebAPK 包名和自动打开设置会保留。不会升级酒馆。安装入口锁定已测试的源码提交，下载到临时目录，在执行安装前核对两个文件的 SHA-256。需要能直接访问 raw.githubusercontent.com。若未显示安装成功提示，请先检查下载报错。

可在首次安装时将自己的 WebAPK 包名放在命令末尾的 `bash -s -- 包名` 中（替换原来的 `bash`），也可安装后在菜单 6 设置。请勿将个人配置提交到仓库。

## 安装目录

0.1.5 支持全新安装或从已完成安装的 0.1.1 更新。仍使用分散目录的 0.1.0 用户需先完成 [0.1.1 更新](https://github.com/changbiefu/Linger/tree/b8009ac0d13427d205ccedc7fb88645b7ac178ab)，对应安装命令如下。已使用 ~/Linger 的用户跳过此步。

```bash
curl -qfsSL https://raw.githubusercontent.com/changbiefu/Linger/b8009ac0d13427d205ccedc7fb88645b7ac178ab/install.sh | bash
```

| 位置 | 内容 |
| --- | --- |
| `~/Linger/` | 主程序 linger.sh 和维护工具 setup.cjs |
| `~/Linger/config/` | 酒馆目录、端口、WebAPK 包名和启动偏好 |
| `~/Linger/runtime/` | 进程状态与锁，旧进程状态不沿用 |
| `~/Linger/backups/` | 最初的 .bashrc、安装记录及必要的恢复副本 |

两个外部入口仍保留在 Termux 的固定位置。共享的 `~/.bashrc` 负责新会话菜单，`~/.shortcuts/Linger` 供另行安装的 Termux:Widget 使用。原来的 ERALINK 程序目录不会被删除。

开屏备份可能含个人环境设置，不要公开分享。

## 环境与其他安装方式

适用环境为 Termux 的 Bash、已有依赖的 SillyTavern（按 1.18.0 对接），默认目录为 `~/SillyTavern`，本机 HTTP 端口为 8000。需要 Node.js、curl、flock、awk、grep。缺少 flock 时可在 Termux 中安装 util-linux。

1. 先在原窗口按 Ctrl+C 停止旧酒馆并退出旧菜单。不要卸载 ERALINK，也不要删除酒馆数据。
2. 从源码安装时请将仓库放在其他位置（例如 ~/src/Linger），保留 ~/Linger 作为安装目录。在仓库目录执行 `node setup.cjs`。如拿到独立的离线安装包，改用 `bash ~/storage/downloads/Linger-0.1.5.sh` 即可，无需两次安装。下载目录不可访问时先运行 `termux-setup-storage` 并按手机提示授权。
3. 从 Termux 左侧抽屉新建会话。菜单 6 可修改安装目录、端口、WebAPK 包名和从菜单启动后是否自动打开界面。从源码安装时默认使用系统浏览器。Chrome 的 chrome://webapks 页面可查看包名。
4. 选择 1，等待酒馆就绪。仅在本机访问 /csrf-token 判断就绪，不需要填写模型 API 密钥。

安装器将启动代码加入 ~/.bashrc。可识别的 ERALINK 2.0.4 标记段会替换为 Linger 入口，其他内容保留，原文备份到 ~/Linger/backups/original。识别不了的旧配置会中止安装。原有会话不会自动刷新，重新切回已有的日志会话也不会弹菜单。若使用 Zsh 或登录脚本未读取 ~/.bashrc，可在命令行运行 `bash ~/Linger/linger.sh`。

## 更新管理（菜单 7）

主菜单显示本地版本。有较新版本时显示箭头。首次进入菜单和上次检查成功满 72 小时后，Linger 会在后台向 GitHub 查询两个版本，结束后退出。按 4 重绘菜单即可看到结果。离线时保留上次结果，没有箭头也可能是尚未查到新版。桌面快捷入口不查更新。

| 按键 | 功能 |
| --- | --- |
| 7 → 1 | 立即联网检查两项，跳过缓存，不安装 |
| 7 → 2 | 更新酒馆。选 1 先备份再更新，选 2 直接更新，其他键取消 |
| 7 → 3 | 更新 Linger。输入 y 确认，安装成功后重新进入菜单 |
| 7 → 0 | 返回主菜单 |

更新前请等消息保存，停止酒馆。Linger 更新使用本仓库 main 上的安装器，保留已有设置。酒馆更新要求已安装 git 和 npm，使用官方 HTTPS 来源的 release 分支，只允许快进合并。有本地改动、历史分叉或端口占用时停止，不强制覆盖。源码合并后运行 npm install --no-save --no-audit --no-fund。若依赖安装失败，再选 7 → 2 可重试，不自动回滚。

备份需要 tar 和足够空间。压缩包保存在 ~/Linger/backups/st-*.tar.gz，包含默认 data 目录和 config.yaml，可能含密钥和聊天内容，请勿公开。自定义数据路径、外部链接指向的内容、源码及其他目录不在备份范围内。

## 停止与重启

| 操作 | 效果 |
| --- | --- |
| 日志窗口按 Ctrl+C（Termux 可用音量下键加 C） | 停止酒馆。菜单入口回到菜单，桌面入口结束快捷任务 |
| 左侧抽屉 → New session → 2 | 另一窗口请求停止，让原窗口退出酒馆 |
| 左侧抽屉 → New session → 3 | 请求原窗口先停止再拉起，继续在原窗口看日志 |
| 4 / 5 / 6 | 刷新状态 / 打开已就绪的酒馆 / 设置 |
| 0 | 退出当前菜单，进入命令行，不停止其他会话 |
| 1 或重复点击桌面图标 | 已就绪则直接打开，启动中则提示等待 |

停止前请等回复生成并保存完成。停止与重启请求通过 SIGTERM 通知酒馆，不会强制杀进程。若酒馆未退出，请看原始终端。命令行同样支持 `bash ~/Linger/linger.sh status`，末尾可换成 start、quick、stop、restart、menu。

## 桌面入口

0.1.5 优先像点桌面图标一样打开 Chrome WebAPK，尽量保留现有页面。只有启动入口明确报错时才改用网址打开。若安卓已回收页面，重新加载仍可能发生。

1. 从菜单按 0 回到命令行，输入 `echo "${TERMUX_APP__APK_RELEASE:-${TERMUX_APK_RELEASE:-UNKNOWN}}"`。
2. 根据结果安装相同来源的 Termux:Widget。GITHUB 对应 [GitHub Releases](https://github.com/termux/termux-widget/releases/latest) 中的 APK，F_DROID 对应 [F-Droid](https://f-droid.org/packages/com.termux.widget/) 的 Download APK。GOOGLE_PLAY_STORE 可先在小组件中找内置的 Termux 快捷方式。其他结果请先核对来源，避免混装或卸载 Termux。
3. 打开一次 Termux:Widget。在安卓桌面长按空白处，进入小组件，搜索 Termux，选择单个快捷方式，选 Linger。若只看到列表组件，可添加该组件，刷新后点 Linger。
4. 安装器已生成 ~/.shortcuts/Linger，点击后以终端前台会话启动，保留原生日志。请保留已有的 SillyTavern 图标。

首次测试先用菜单启动一次，确认本机端口、包名和 Chrome 已安装的起始地址一致。桌面入口始终尝试打开界面。若安卓限制自动跳转，可手动点原酒馆图标。默认浏览器只是备用入口，可能显示地址栏。桌面入口在部分设备可能需要先点 Termux 通知。

若出现酒馆日志却没有跳转，请留意最后的「Linger ·」提示。等待就绪表示仍在检查本地服务，调用失败会显示错误摘要并尝试默认浏览器。「已发送打开请求」只表示命令已发出，安卓未必将窗口带到前台。此时直接点原酒馆图标即可，无需重启或重复点快捷方式。版本 0.1.3 将界面跳转和进程控制的检查分开，系统限制访问进程信息时仍可尝试自动打开。

## 范围与恢复

- 仅管理自己启动且通过进程身份检查的单个实例。其他启动器已启动的服务只允许打开。系统若限制读取自身进程信息，跨窗口控制可能不可用。请使用原窗口 Ctrl+C。
- 沿用旧启动器的 4096 MiB Node 老生代上限。通过命令行传入端口并关闭酒馆自身自动打开浏览器的行为，不改 config.yaml。自定义 HTTPS、登录验证或非标准路径可能导致就绪探测超时。90 秒后停止等待，酒馆继续运行。
- 恢复原开屏前先停止酒馆，在命令行运行 `node ~/Linger/setup.cjs undo`。恢复会移除由本版本生成且未改动的快捷脚本，保留 Linger 设置与程序。安装后若编辑过 ~/.bashrc，自动恢复会拒绝覆盖，请对照备份手动合并。桌面图标可手动移除。
- 本版只更新已有酒馆，不安装新酒馆、不删除酒馆或清理数据。不会自动修改旧启动器目录。

## 开发验证

在 Linux 上使用 Node.js、Bash、curl、util-linux 和 Python 3（含 pexpect）执行：

```sh
python3 tests/setup.py
python3 tests/test.py
python3 tests/updates.py
bash bundle.sh > Linger-0.1.5.sh
bash tests/online.sh
```

测试使用临时 HOME、模拟 HTTP 服务、模拟安卓命令及伪终端。可给 bundle.sh 传入本机 WebAPK 包名生成个人安装包。请勿将个人安装包加入仓库。安卓实机验收需分别测试首次启动、重复点按、跨会话重启、Ctrl+C、桌面启动和恢复。
