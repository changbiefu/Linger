// Linger 0.1.1 · all paths except the two Termux entry points live under ~/Linger.
const fs = require('node:fs');
const path = require('node:path');
const {createHash} = require('node:crypto');
const {spawnSync} = require('node:child_process');
const home = process.env.HOME;
const file = (...p) => path.join(home, ...p);
const root = file('Linger');
const base = (...p) => path.join(root, ...p);
const backup = name => base('backups', name);
const rc = file('.bashrc');
const shortcut = file('.shortcuts/Linger');
const old = file('.local/share/linger');
const oldCfg = file('.config/linger');
const oldRun = file('.local/state/linger');
const prefix = process.env.PREFIX || '/data/data/com.termux/files/usr';
const begin = '# >>> Linger >>>';
const end = '# <<< Linger <<<';
const oldHook = [
  begin,
  'if [[ $- == *i* && -t 0 && -t 1 && -f "$HOME/.local/share/linger/linger.sh" && -z ${LINGER_SKIP:-} ]]; then',
  '    bash "$HOME/.local/share/linger/linger.sh" menu || :',
  'fi', end,
].join('\n');
const oldWidget = '#!' + prefix + '/bin/bash\n# Linger shortcut\nexec bash "$HOME/.local/share/linger/linger.sh" quick\n';
const upgrade = s => s.replaceAll('$HOME/.local/share/linger/', '$HOME/Linger/');
const hook = upgrade(oldHook);
const widget = upgrade(oldWidget);
const check = (ok,msg) => { if (!ok) throw new Error(msg); };
const stat = p => fs.lstatSync(p,{throwIfNoEntry:false});
const read = p => stat(p) ? fs.readFileSync(p,'utf8') : '';
const digest = data => createHash('sha256').update(data).digest('hex');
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
  if(stat(backup('pre-migration.bashrc'))) {
    const previous=read(backup('pre-migration.bashrc'));
    const original=read(backup('original'));
    const legacy=original.match(/^#eralink_autostart\r?$[\s\S]*?^#eralink_autostart_end\r?$/m);
    check(previous.replace(oldHook,()=>hook)===read(rc),'备份与开屏内容不匹配，已停止。');
    write(rc,previous.replace(oldHook,()=>legacy?.[0] || ''));
  } else if(stat(backup('no-rc'))) fs.unlinkSync(rc);
  else write(rc,fs.readFileSync(backup('original')));
  if(read(shortcut)===widget) fs.unlinkSync(shortcut);
  fs.renameSync(backup('installed'),backup('rolled-back'));
  console.log('已恢复原开屏设置。保留 Linger 程序和设置，未更改酒馆。');
}
// Only a verified 0.1.0 installation qualifies for automatic removal.
function collect() {
  const items=[];
  for(const [dir,pattern,target] of [
    [old,/^(linger\.sh|setup\.cjs|installed|no-rc|original(\.\d+)?)$/,'backups'],
    [oldCfg,/^(path|port|package|auto)$/,'config'],
    [oldRun,/^(owner\.lock|control\.lock|child(\.tmp)?|request\.[a-f0-9]{32})$/,'runtime'],
  ]) {
    if(!stat(dir)) continue;
    for(const name of fs.readdirSync(dir)) {
      if(!pattern.test(name)) continue;
      const p=path.join(dir,name);
      plain(p);
      const data=fs.readFileSync(p);
      if(target==='runtime' && name.endsWith('.lock') && data.length) continue;
      const keep=target==='config' || name==='no-rc' || name.startsWith('original');
      items.push({p,data,dest:keep ? path.join(target,name) : null});
    }
  }
  return items;
}
function cleanup() {
  const pending=backup('migration.json');
  if(!stat(pending)) return;
  const journal=JSON.parse(read(pending));
  const items=collect();
  for(const item of items) {
    const hash=digest(item.data);
    check(journal.files[path.relative(home,item.p)]===hash,'旧文件有变化，已保留：'+item.p);
    if(item.dest) check(digest(fs.readFileSync(base(item.dest)))===hash,'迁移校验失败，保留旧文件：'+item.p);
  }
  for(const item of items) fs.unlinkSync(item.p);
  for(const p of [old,oldCfg,oldRun,file('.local/share'),file('.local/state'),file('.local'),file('.config')]) {
    if(!journal.dirs.includes(path.relative(home,p))) continue;
    try { fs.rmdirSync(p); }
    catch(e) {
      if(!['ENOENT','ENOTEMPTY','EEXIST'].includes(e.code)) throw e;
      if([old,oldCfg,oldRun].includes(p) && e.code!=='ENOENT') console.log('未识别的内容已保留：'+p);
    }
  }
  fs.unlinkSync(pending);
  console.log('已迁移设置与开屏备份，旧版专属文件清理完成。');
}
// A journal inside the new tree lets a retry finish an interrupted switch.
function activate() {
  const after=read(backup('installed'));
  const before=read(backup('previous'));
  check(read(rc)===before || read(rc)===after,'安装时 .bashrc 已变化，保留原文件。');
  check(!stat(shortcut) || [widget,oldWidget].includes(read(shortcut)),'已有同名快捷方式，未覆盖。');
  mkdir(path.dirname(shortcut));
  write(shortcut,widget,0o700);
  if(read(rc)!==after) write(rc,after);
  check(read(rc)===after && read(shortcut)===widget,'入口验证失败。');
  cleanup();
  fs.rmSync(backup('previous'),{force:true});
}
function main() {
  process.umask(0o077);
  lock(home);
  for(const dir of [root,base('backups'),base('config'),base('runtime'),file('.shortcuts')]) plain(dir,true);
  for(const p of [rc,shortcut,base('linger.sh'),base('setup.cjs'),...['installed','original','previous','migration.json','no-rc','rolled-back','pre-migration.bashrc'].map(backup)]) plain(p);
  const existing=!!stat(root) && fs.readdirSync(root).length>0;
  if(existing) {
    check(read(base('linger.sh')).includes('# Linger 0.1.') && stat(backup('original')) &&
        (stat(backup('installed')) || stat(backup('rolled-back'))),'已有其他 ~/Linger 目录，未覆盖。');
    idle(base('runtime'));
  }
  if(process.argv[2]==='undo') {
    check(!stat(backup('previous')),'请先重新执行安装命令完成迁移。');
    return restore();
  }
  for(const name of ['bash','flock','curl','awk','grep']) {
    check(spawnSync('bash',['-c','command -v '+name]).status===0,'缺少 '+name);
  }
  const source=fs.readFileSync(path.join(__dirname,'linger.sh'));
  check(source.includes('Linger 0.1.1') && spawnSync('bash',['-n'],{input:source}).status===0,'启动脚本不完整。');
  const pkg=process.env.LINGER_WEBAPK || '';
  check(!pkg || /^org\.chromium\.webapk\.[a-zA-Z0-9_]+$/.test(pkg),'WebAPK 包名无效');
  const before=read(rc);
  const migrating=before.includes(oldHook) || !!stat(backup('migration.json'));
  if(migrating) {
    for(const dir of ['.local','.config','.local/share','.local/state']) plain(file(dir),true);
    for(const dir of [old,oldCfg,oldRun]) plain(dir,true);
    idle(oldRun);
  }
  check(!stat(shortcut) || read(shortcut)===widget || (migrating && read(shortcut)===oldWidget),'已有同名快捷方式，未覆盖。');
  if(existing && stat(backup('previous'))) {
    activate();
  } else if(existing) {
    const reinstall=!!stat(backup('rolled-back'));
    if(reinstall) {
      check(!before.includes(begin) && !before.includes(end),'已有不同的开屏入口，未覆盖。');
      const after=freshHook(before);
      for(const key of ['original','pre-migration.bashrc']) {
        if(stat(backup(key))) fs.renameSync(backup(key),backup(key+'.'+Date.now()));
      }
      if(stat(rc)) fs.rmSync(backup('no-rc'),{force:true});
      else write(backup('no-rc'),'');
      write(backup('original'),before);
      write(backup('installed'),after);
      fs.unlinkSync(backup('rolled-back'));
    } else {
      check(before.includes(hook) && !migrating,'开屏入口已变化，未覆盖。');
    }
    write(base('linger.sh'),source,0o700);
    write(base('setup.cjs'),fs.readFileSync(__filename));
    if(reinstall) write(backup('previous'),before);
    mkdir(path.dirname(shortcut));
    write(shortcut,widget,0o700);
    if(reinstall) activate();
  } else {
    let after,original,items=[];
    if(migrating) {
      items=collect();
      const hashes={
        'linger.sh':'fa88c2527dc244207040b9b2929ad0583dd7b85dd6e309a4626028ff37aa7880',
        'setup.cjs':'e869a7ce973c30371d01b1f884b2a3d3e52a08018f90c87fe6e724af57526743'
      };
      for(const [name,sha] of Object.entries(hashes))
        check(digest(fs.readFileSync(path.join(old,name)))===sha,'旧版程序被修改，已保留：'+name);
      check(stat(path.join(old,'original')) && read(path.join(old,'installed')).includes(oldHook),'缺少原始备份，保留旧版。');
      const prev=read(path.join(old,'installed'));
      original=read(path.join(old,'original'));
      check(freshHook(original).replace(hook,()=>oldHook)===prev,'旧版开屏备份不匹配。');
      check(before.split(oldHook).length===2,'旧入口重复，未修改。');
      after=before.replace(oldHook,()=>hook);
    } else {
      check(!before.includes(begin) && !before.includes(end),'已有不同的开屏入口，未覆盖。');
      after=freshHook(before);
      original=before;
    }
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
      if(migrating) {
        for(const i of items) if(i.dest) put(i.dest,i.data);
        const files=Object.fromEntries(items.map(i=>[path.relative(home,i.p),digest(i.data)]));
        const dirs=[old,oldCfg,oldRun].filter(p=>stat(p)).flatMap(p=>{
          const d=path.relative(home,p);
          return [d,path.dirname(d),d.split('/')[0]];
        });
        put('backups/migration.json',JSON.stringify({files,dirs}));
        // Keep subsequent user edits intact, including when undoing this install.
        if(before!==read(path.join(old,'installed'))) {
          put('backups/pre-migration.bashrc',before);
        }
      } else {
        put('backups/original',original);
        if(!stat(rc)) put('backups/no-rc','');
      }
      put('backups/previous',before);
      put('backups/installed',after);
      check(!stat(root) || fs.readdirSync(root).length===0,'目标目录已出现，未覆盖。');
      fs.renameSync(stage,root);
    } finally { fs.rmSync(stage,{recursive:true,force:true}); }
    activate();
  }
  if(pkg && !stat(base('config/package'))) write(base('config/package'),pkg+'\n');
  console.log('Linger 0.1.1 已安装到 ~/Linger。请退出旧菜单，新建 Termux 会话。');
  console.log('恢复原开屏：node ~/Linger/setup.cjs undo');
}
try { main(); } catch(e) { console.error(e.message); process.exitCode=1; }
