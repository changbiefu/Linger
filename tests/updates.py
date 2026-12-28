"""Run both update paths in a disposable HOME without contacting GitHub."""
import os, subprocess, tempfile, tarfile, time, fcntl
from pathlib import Path

root=Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory() as tmp:
    home=Path(tmp)
    app=home/'Linger'
    state=app/'runtime'
    st=home/'SillyTavern'
    upstream=home/'upstream'
    env=dict(os.environ,HOME=tmp,PATH=tmp+':'+os.environ['PATH'],GIT_CONFIG_GLOBAL='/dev/null')
    def run(*args,cwd=home):
        return subprocess.check_output(args,cwd=cwd,env=env,text=True).strip()
    def menu(keys,expected):
        result=subprocess.run(['bash',app/'linger.sh'],input='7\n'+keys+'\n0\n0\n',
            env=env,capture_output=True,text=True,timeout=20)
        assert expected in result.stdout, (result.stdout,result.stderr)
    def stub(name,body):
        p=home/name
        p.write_text('#!/bin/bash\n'+body)
        p.chmod(0o700)
    run('node',root/'setup.cjs')
    (state/'checked').write_text(str(int(time.time())))
    run('git','init','-q','-b','release',upstream)
    def commit(version):
        (upstream/'package.json').write_text('{"name":"sillytavern","version":"'+version+'"}')
        run('git','add','.',cwd=upstream)
        run('git','-c','user.name=Local','-c','user.email=test@example.invalid','commit','-qm',version,cwd=upstream)
    (upstream/'server.js').write_text('test')
    (upstream/'.gitignore').write_text('data/\nconfig.yaml\n')
    commit('1.9.0')
    run('git','clone','-q',upstream,st)
    commit('1.10.0')
    (st/'data').mkdir()
    (st/'data/test').write_text('keep')
    (st/'config.yaml').write_text('test: true')
    git=run('which','git')
    stub('git',f'''if [[ "$*" == "remote get-url origin" ]]; then
    echo https://github.com/SillyTavern/SillyTavern.git
else exec "{git}" "$@"; fi
''')
    stub('npm','echo called >> "$HOME/npm.log"\n[[ ! -f "$HOME/fail" ]]')
    stub('curl','''case "$*" in
    *127.0.0.1*) printf 000; exit 7 ;;
esac
echo fetch >> "$HOME/requests"
[[ ! -f "$HOME/offline" ]] || exit 7
case "$*" in
    *install.sh*) cp "$HOME/installer" "${!#}" ;;
    *package.json*) cp "$HOME/upstream/package.json" "${!#}" ;;
    *) exit 5 ;;
esac''')
    (home/'installer').write_text("echo '正在下载 Linger 0.1.10 …'\ntouch \"$HOME/installed\"\n")
    menu('0','1.9.0')
    assert not (home/'requests').exists()
    menu('1','1.9.0 → 1.10.0')
    (home/'offline').touch()
    menu('1','保留上次结果')
    menu('3','安装器下载失败')
    (home/'offline').unlink()
    menu('3\nn','0.1.4 → 0.1.10')
    assert not (home/'installed').exists()
    menu('3\ny','正在下载 Linger')
    assert (home/'installed').exists()
    with (state/'owner.lock').open('w') as lock:
        fcntl.flock(lock,fcntl.LOCK_EX)
        menu('2','请先停止酒馆')
        menu('3','请先停止酒馆')
    (st/'local').touch()
    menu('2','本地改动')
    (st/'local').unlink()
    menu('2\n0','直接更新')
    assert not (home/'npm.log').exists()
    (home/'fail').touch()
    menu('2\n1','依赖未装完')
    with tarfile.open(next((app/'backups').glob('st-*.tar.gz'))) as archive:
        assert archive.extractfile('data/test').read()==b'keep'
        assert archive.extractfile('config.yaml').read()==b'test: true'
    (home/'fail').unlink()
    menu('2','酒馆更新完成')
    menu('2','酒馆无需更新')
    assert (st/'data/test').read_text()=='keep'
    print('PASS: versions, cache, offline, confirmation, launcher, locks, dirty tree, backup, Git fast-forward, npm retry')
