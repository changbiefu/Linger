# Linger

为 Termux 设计的轻量级 SillyTavern 启动器。v0.1.1 供已有酒馆的用户试用。

打开新的交互式 Bash 会话进入菜单。桌面快捷方式跳过菜单，前台运行酒馆，等本地服务就绪后打开聊天界面。切回 Termux 即可查看原始日志。Linger 不额外保存日志，不启动管理服务器，不自动下载更新。

## 一键安装与更新

已有酒馆的用户先停止酒馆，退出旧菜单，在 Termux 命令行粘贴下面一行。无需 GitHub 登录或共享存储权限。

```bash
curl -qfsSL https://raw.githubusercontent.com/changbiefu/Linger/main/install.sh | bash
```

再次执行同一条命令可安装当前发布的启动器版本，已有的目录、端口、WebAPK 包名和自动打开设置会保留。不会升级酒馆。安装入口锁定已测试的源码提交，下载到临时目录，在执行安装前核对两个文件的 SHA-256。需要能直接访问 raw.githubusercontent.com。若未显示安装成功提示，请先检查下载报错。

可在首次安装时将自己的 WebAPK 包名放在命令末尾的 `bash -s -- 包名` 中（替换原来的 `bash`），也可安装后在菜单 6 设置。请勿将个人配置提交到仓库。

## 从 0.1.0 迁移

先停止酒馆，在所有旧 Linger 菜单中按 0 退出。运行上方更新命令，看到“旧版专属文件清理完成”后再打开新会话。无需卸载 ERALINK，也无需再输入 WebAPK 包名。

| 位置 | 内容 |
| --- | --- |
| `~/Linger/` | 主程序 linger.sh 和维护工具 setup.cjs |
| `~/Linger/config/` | 酒馆目录、端口、WebAPK 包名和启动偏好 |
| `~/Linger/runtime/` | 进程状态与锁，旧进程状态不沿用 |
| `~/Linger/backups/` | 最初的 .bashrc、安装记录及必要的恢复副本 |

两个外部入口仍保留在 Termux 的固定位置。共享的 `~/.bashrc` 负责新会话菜单，`~/.shortcuts/Linger` 供另行安装的 Termux:Widget 使用。原来的 ERALINK 程序目录不会被删除。

安装器校验旧版程序，先在临时目录保存并读回设置与备份，再切换两个入口并检查内容。最后只清理 `~/.local/share/linger`、`~/.local/state/linger`、`~/.config/linger` 下已识别且内容未变化的旧文件，以及此次迁移涉及的空目录。未识别的内容原样保留。若旧程序被修改、酒馆还在运行或目标路径已有其他内容，先处理提示，不要手动删除旧目录。切换中断后可以重跑同一命令。旧开屏备份可能含个人环境设置，不要公开分享。

## 环境与其他安装方式

适用环境为 Termux 的 Bash、已有依赖的 SillyTavern（按 1.18.0 对接），默认目录为 `~/SillyTavern`，本机 HTTP 端口为 8000。需要 Node.js、curl、flock、awk、grep。缺少 flock 时可在 Termux 中安装 util-linux。

1. 先在原窗口按 Ctrl+C 停止旧酒馆并退出旧菜单。不要卸载 ERALINK，也不要删除酒馆数据。
2. 从源码安装时请将仓库放在其他位置（例如 ~/src/Linger），保留 ~/Linger 作为安装目录。在仓库目录执行 `node setup.cjs`。如拿到独立的离线安装包，改用 `bash ~/storage/downloads/Linger-0.1.1.sh` 即可，无需两次安装。下载目录不可访问时先运行 `termux-setup-storage` 并按手机提示授权。
3. 从 Termux 左侧抽屉新建会话。菜单 6 可修改安装目录、端口、WebAPK 包名和从菜单启动后是否自动打开界面。从源码安装时默认使用系统浏览器。Chrome 的 chrome://webapks 页面可查看包名。
4. 选择 1，等待酒馆就绪。仅在本机访问 /csrf-token 判断就绪，不需要填写模型 API 密钥。

安装器将启动代码加入 ~/.bashrc。可识别的 ERALINK 2.0.4 标记段会替换为 Linger 入口，其他内容保留，原文备份到 ~/Linger/backups/original。识别不了的旧配置会中止安装。原有会话不会自动刷新，重新切回已有的日志会话也不会弹菜单。若使用 Zsh 或登录脚本未读取 ~/.bashrc，可在命令行运行 `bash ~/Linger/linger.sh`。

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

安装与 Termux 签名来源匹配的 [Termux:Widget](https://github.com/termux/termux-widget)。长按桌面空白处，打开小组件，找到 Termux:Widget 的 Termux shortcut，选 Linger。安装器生成的是 ~/.shortcuts/Linger，前台终端保留酒馆输出。请保留已有的 SillyTavern 图标。

首次测试先用菜单启动一次，确认本机端口、包名和 Chrome 已安装的起始地址一致。桌面入口始终尝试打开界面。若安卓限制自动跳转，可手动点原酒馆图标。默认浏览器只是备用入口，可能显示地址栏。桌面入口在部分设备可能需要先点 Termux 通知。

## 范围与恢复

- 仅管理自己启动且通过进程身份检查的单个实例。其他启动器已启动的服务只允许打开。系统若限制读取自身进程信息，跨窗口控制可能不可用。请使用原窗口 Ctrl+C。
- 沿用旧启动器的 4096 MiB Node 老生代上限。通过命令行传入端口并关闭酒馆自身自动打开浏览器的行为，不改 config.yaml。自定义 HTTPS、登录验证或非标准路径可能导致就绪探测超时。90 秒后停止等待，酒馆继续运行。
- 恢复原开屏前先停止酒馆，在命令行运行 `node ~/Linger/setup.cjs undo`。恢复会移除由本版本生成且未改动的快捷脚本，保留 Linger 设置与程序。安装后若编辑过 ~/.bashrc，自动恢复会拒绝覆盖，请对照备份手动合并。桌面图标可手动移除。
- 本版没有安装、更新、删除酒馆或清理数据的功能。不会自动修改旧启动器目录。

## 开发验证

在 Linux 上使用 Node.js、Bash、curl、util-linux 和 Python 3（含 pexpect）执行：

```sh
python3 tests/setup.py
python3 tests/test.py
bash bundle.sh > Linger-0.1.1.sh
# 使用旧版源码副本测试迁移
git archive 495249a73819c2e29f9b61bcf375415d58a18d02 linger.sh setup.cjs | (mkdir -p /tmp/linger-010 && tar -x -C /tmp/linger-010)
python3 tests/migration.py /tmp/linger-010
bash tests/online.sh
```

测试使用临时 HOME、模拟 HTTP 服务、模拟安卓命令及伪终端。可给 bundle.sh 传入本机 WebAPK 包名生成个人安装包。请勿将个人安装包加入仓库。安卓实机验收需分别测试首次启动、重复点按、跨会话重启、Ctrl+C、桌面启动和恢复。
