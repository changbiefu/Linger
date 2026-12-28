// Linger 0.1.2 · all paths except the two Termux entry points live under ~/Linger.
const fs = require('node:fs');
const path = require('node:path');
const {spawnSync} = require('node:child_process');
const home = process.env.HOME;
const file = (...p) => path.join(home, ...p);
const root = file('Linger');
const base = (...p) => path.join(root, ...p);
const backup = name => base('backups', name);
const rc = file('.bashrc');
const shortcut = file('.shortcuts/Linger');
const prefix = process.env.PREFIX || '/data/data/com.termux/files/usr';
const begin = '# >>> Linger >>>';
const end = '# <<< Linger <<<';
const hook = [
  begin,
  'if [[ $- == *i* && -t 0 && -t 1 && -f "$HOME/Linger/linger.sh" && -z ${LINGER_SKIP:-} ]]; then',
  '    bash "$HOME/Linger/linger.sh" menu || :',
  'fi', end,
].join('\n');
const widget = '#!' + prefix + '/bin/bash\n# Linger shortcut\nexec bash "$HOME/Linger/linger.sh" quick\n';
const check = (ok,msg) => { if (!ok) throw new Error(msg); };
const stat = p => fs.lstatSync(p,{throwIfNoEntry:false});
const read = p => stat(p) ? fs.readFileSync(p,'utf8') : '';
const mkdir = p => fs.mkdirSync(p,{recursive:true,mode:0o700});
const locks = [];
function plain(p,dir=false) {
  const s=stat(p);
  check(!s || (dir ? s.isDirectory() : s.isFile()),'路径类型不符或存在链接，已停止：'+p);
}
function write(p,data,mode=0o600) {
  plain(p);
  const tmp=p+'.tmp-'+process.pid;
  fs.writeFileSync(tmp,data,{mode,flag:'wx'});
  fs.renameSync(tmp,p);
}
// flock locks the inherited open file description until this process exits.
function lock(p) {
  const fd=fs.openSync(p,'r');
  locks.push(fd);
  check(spawnSync('flock',['-n','3'],{stdio:['ignore','ignore','inherit',fd]}).status===0,
    '酒馆或另一个安装器正在运行，请先退出后再试。');
}
function idle(dir) {
  const owner=path.join(dir,'owner.lock');
  const child=path.join(dir,'child');
  plain(owner); plain(child);
  if(stat(owner)) lock(owner);
  const pid=read(child).split(' ')[0];
  check(!/^\d+$/.test(pid) || !fs.existsSync('/proc/'+pid),'发现仍在运行的进程，请先停止酒馆。');
}
function freshHook(before) {
  const legacy=/^#eralink_autostart\r?\n# 随行终端 \(Eralink\) 自动启动\r?\ncd "([^"\n]+)" && bash "\1\/eralink\/core\.sh"\r?\ncd "\1"\r?\n\r?\n#eralink_autostart_end\r?$/m;
  const m=before.match(legacy);
  const rest=m && m[1]===home ? before.replace(legacy,'') : before;
  check(!/eralink_autostart|eralink\/core\.sh/i.test(rest),'非标准 ERALINK 开屏设置，未覆盖。');
  return m ? before.replace(legacy,()=>hook) : before+(before && !before.endsWith('\n')?'\n':'')+hook+'\n';
}
function restore() {
  check(stat(backup('installed')) && stat(backup('original')), '没有可恢复的开屏备份。');
  check(read(backup('installed'))===read(rc),'安装后 .bashrc 已变化，请对照 ~/Linger/backups/original 手动合并。');
  const original=read(backup('original'));
  const current=read(rc);
  if(freshHook(original)===current) {
    if(stat(backup('no-rc'))) fs.unlinkSync(rc);
    else write(rc,fs.readFileSync(backup('original')));
  } else {
    // Preserve additional shell settings recorded with the installed hook.
    check(current.split(hook).length===2,'找不到唯一的开屏入口，请检查备份。');
    const legacy=original.match(/^#eralink_autostart\r?$[\s\S]*?^#eralink_autostart_end\r?$/m);
    write(rc,current.replace(hook,()=>legacy?.[0] || ''));
  }
  if(read(shortcut)===widget) fs.unlinkSync(shortcut);
  fs.renameSync(backup('installed'),backup('rolled-back'));
  console.log('已恢复原开屏设置。保留 Linger 程序和设置，未更改酒馆。');
}
function activate() {
  const after=read(backup('installed'));
  const before=read(backup('previous'));
  check(read(rc)===before || read(rc)===after,'安装时 .bashrc 已变化，保留原文件。');
  check(!stat(shortcut) || read(shortcut)===widget,'已有同名快捷方式，未覆盖。');
  mkdir(path.dirname(shortcut));
  write(shortcut,widget,0o700);
  if(read(rc)!==after) write(rc,after);
  check(read(rc)===after && read(shortcut)===widget,'入口验证失败。');
  fs.rmSync(backup('previous'),{force:true});
}
function main() {
  process.umask(0o077);
  lock(home);
  for(const dir of [root,base('backups'),base('config'),base('runtime'),file('.shortcuts')]) plain(dir,true);
  for(const p of [rc,shortcut,base('linger.sh'),base('setup.cjs'),...['installed','original','previous','no-rc','rolled-back'].map(backup)]) plain(p);
  const existing=!!stat(root) && fs.readdirSync(root).length>0;
  if(existing) {
    check(read(base('linger.sh')).includes('# Linger 0.1.') && stat(backup('original')) &&
        (stat(backup('installed')) || stat(backup('rolled-back'))),'已有其他 ~/Linger 目录，未覆盖。');
    idle(base('runtime'));
  }
  if(process.argv[2]==='undo') {
    check(!stat(backup('previous')),'请先完成上一次安装。');
    return restore();
  }
  for(const name of ['bash','flock','curl','awk','grep']) {
    check(spawnSync('bash',['-c','command -v '+name]).status===0,'缺少 '+name);
  }
  const source=fs.readFileSync(path.join(__dirname,'linger.sh'));
  check(source.includes('Linger 0.1.2') && spawnSync('bash',['-n'],{input:source}).status===0,'启动脚本不完整。');
  const pkg=process.env.LINGER_WEBAPK || '';
  check(!pkg || /^org\.chromium\.webapk\.[a-zA-Z0-9_]+$/.test(pkg),'WebAPK 包名无效');
  if(existing && stat(backup('previous'))) activate();
  const before=read(rc);
  check(!stat(shortcut) || read(shortcut)===widget,'已有同名快捷方式，未覆盖。');
  if(existing) {
    const reinstall=!!stat(backup('rolled-back'));
    if(reinstall) {
      check(!before.includes(begin) && !before.includes(end),'已有不同的开屏入口，未覆盖。');
      const after=freshHook(before);
      fs.copyFileSync(backup('original'),backup('original.'+Date.now()),fs.constants.COPYFILE_EXCL);
      if(stat(rc)) fs.rmSync(backup('no-rc'),{force:true});
      else write(backup('no-rc'),'');
      write(backup('original'),before);
      write(backup('installed'),after);
      fs.unlinkSync(backup('rolled-back'));
    } else {
      check(before.includes(hook),'开屏入口已变化，未覆盖。');
    }
    write(base('linger.sh'),source,0o700);
    write(base('setup.cjs'),fs.readFileSync(__filename));
    if(reinstall) write(backup('previous'),before);
    mkdir(path.dirname(shortcut));
    write(shortcut,widget,0o700);
    if(reinstall) activate();
  } else {
    check(!before.includes(begin) && !before.includes(end),'已有不同的开屏入口，未覆盖。');
    const after=freshHook(before);
    const stage=fs.mkdtempSync(file('.linger-stage-'));
    try {
      for(const name of ['backups','config','runtime']) mkdir(path.join(stage,name));
      const put=(name,data,mode) => {
        const dest=path.join(stage,name);
        write(dest,data,mode);
        check(fs.readFileSync(dest).equals(Buffer.from(data)),'写入校验失败：'+name);
      };
      put('linger.sh',source,0o700);
      put('setup.cjs',fs.readFileSync(__filename));
      put('backups/original',before);
      if(!stat(rc)) put('backups/no-rc','');
      put('backups/previous',before);
      put('backups/installed',after);
      check(!stat(root) || fs.readdirSync(root).length===0,'目标目录已出现，未覆盖。');
      fs.renameSync(stage,root);
    } finally { fs.rmSync(stage,{recursive:true,force:true}); }
    activate();
  }
  if(pkg && !stat(base('config/package'))) write(base('config/package'),pkg+'\n');
  console.log('Linger 0.1.2 已安装到 ~/Linger。请退出旧菜单，新建 Termux 会话。');
  console.log('恢复原开屏：node ~/Linger/setup.cjs undo');
}
try { main(); } catch(e) { console.error(e.message); process.exitCode=1; }
