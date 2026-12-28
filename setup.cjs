// Termux installation helper. No npm modules or network required.
const fs = require('node:fs');
const path = require('node:path');
const {spawnSync} = require('node:child_process');
const home = process.env.HOME;
const file = (...parts) => path.join(home,...parts);
const base = file('.local','share','linger');
const rc = file('.bashrc');
const shortcut = file('.shortcuts','Linger');
const cfg = file('.config','linger');
const prefix = process.env.PREFIX || '/data/data/com.termux/files/usr';
const script = path.join(base, 'linger.sh');
const saved = path.join(base, 'original');
const installed = path.join(base, 'installed');
const begin = '# >>> Linger >>>';
const end = '# <<< Linger <<<';
const hook = [
  begin,
  'if [[ $- == *i* && -t 0 && -t 1 && -f "$HOME/.local/share/linger/linger.sh" && -z ${LINGER_SKIP:-} ]]; then',
  '    bash "$HOME/.local/share/linger/linger.sh" menu || :',
  'fi',
  end,
].join('\n');
const widget = '#!' + prefix + '/bin/bash\n# Linger shortcut\nexec bash "$HOME/.local/share/linger/linger.sh" quick\n';
const read = p => fs.existsSync(p) ? fs.readFileSync(p,'utf8') : '';
const check = (ok,why) => { if (!ok) throw new Error(why); };
function write(p,data,mode=0o600) {
  const tmp = p+'.tmp-'+process.pid;
  fs.writeFileSync(tmp,data,{mode,flag:'wx'});
  fs.renameSync(tmp,p);
}
function main() {
  process.umask(0o077);
  const undo = process.argv[2] === 'undo';
  for (const p of [rc,shortcut,base,cfg,script]) {
    const st = fs.lstatSync(p,{throwIfNoEntry:false});
    check(!st?.isSymbolicLink(), '检测到符号链接，未更改 '+p);
  }
  const before=read(rc);
  if(undo) {
    check(fs.existsSync(installed) && !fs.existsSync(path.join(base,'rolled-back')), '没有待恢复的安装。');
    check(read(installed)===before,'安装后 .bashrc 已变化，保留现状。请手动移除 Linger 标记段并参考备份。');
    check(fs.existsSync(saved),'找不到备份，未恢复。');
    if(fs.existsSync(path.join(base,'no-rc'))) fs.unlinkSync(rc);
    else write(rc,read(saved));
    if(read(shortcut)===widget) fs.unlinkSync(shortcut);
    fs.renameSync(installed,path.join(base,'rolled-back'));
    console.log('已恢复原开屏设置。保留 Linger 程序和设置，未更改酒馆。');
    return;
  }
  for (const name of ['bash','flock','curl','awk','grep']) {
    check(spawnSync('bash',['-c','command -v '+name]).status===0,'缺少 '+name+'。请检查 Termux 依赖，flock 由 util-linux 提供。');
  }
  const source=read(path.join(__dirname,'linger.sh'));
  check(source.includes('Linger 0.1.0') && spawnSync('bash',['-n'],{input:source}).status===0,'启动脚本不完整。');
  check(!fs.existsSync(shortcut) || read(shortcut)===widget, '已有同名快捷方式，未覆盖。');
  check(!before.includes(begin) || (before===read(installed) && before.includes(hook)), '已有不同的 Linger 配置，未覆盖。');
  const first=!before.includes(begin);
  let after=before;
  if(first) {
    check(!fs.existsSync(installed),'已有安装备份，未覆盖。');
    // Only replace the known ERALINK 2.0.4 block. Never execute rc as data.
    const legacy=/^#eralink_autostart\r?\n# 随行终端 \(Eralink\) 自动启动\r?\ncd "([^"\n]+)" && bash "\1\/eralink\/core\.sh"\r?\ncd "\1"\r?\n\r?\n#eralink_autostart_end\r?$/m;
    const match=before.match(legacy);
    const rest=match && match[1]===home ? before.replace(legacy,'') : before;
    check(!/eralink_autostart|eralink\/core\.sh/i.test(rest),'发现非标准 ERALINK 开屏设置，已停止。请保留 .bashrc 并检查启动段。');
    after=match ? before.replace(legacy,()=>hook) : before+(before && !before.endsWith('\n')?'\n':'')+hook+'\n';
  }
  const pkg=process.env.LINGER_WEBAPK || '';
  check(!pkg || /^org\.chromium\.webapk\.[a-zA-Z0-9_]+$/.test(pkg),'WebAPK 包名无效');
  for(const p of [base,cfg,path.dirname(shortcut)]) fs.mkdirSync(p,{recursive:true,mode:0o700});
  if(first){
    if(fs.existsSync(saved)) fs.copyFileSync(saved,saved+'.'+Date.now(),fs.constants.COPYFILE_EXCL);
    write(saved,before);
    for(const marker of ['no-rc','rolled-back']) fs.rmSync(path.join(base,marker),{force:true});
    if(!fs.existsSync(rc)) write(path.join(base,'no-rc'),'');
  }
  write(script,source,0o700);
  write(path.join(base,'setup.cjs'),fs.readFileSync(__filename),0o600);
  if(pkg && !fs.existsSync(path.join(cfg,'package'))) write(path.join(cfg,'package'),pkg+'\n');
  write(shortcut,widget,0o700);
  if(first){
    check(read(rc)===before,'安装时 .bashrc 已改变，未覆盖。');
    write(installed,after);
    write(rc,after);
  }
  console.log('Linger 0.1.0 已安装。打开一个新的 Termux Bash 会话即可看到菜单。');
  console.log('在桌面添加 Termux:Widget 的快捷方式，选择 Linger。');
  console.log('恢复原开屏：node ~/.local/share/linger/setup.cjs undo');
}
try { main(); } catch(e) { console.error(e.message); process.exitCode=1; }
