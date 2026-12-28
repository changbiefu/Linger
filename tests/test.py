"""Linux integration test with a disposable HOME and fake SillyTavern."""
import os, pathlib, socket, subprocess, tempfile, time, signal
import pexpect
root=pathlib.Path(__file__).resolve().parents[1]
script=str(root/'linger.sh')
def wait_for(predicate):
    for _ in range(100):
        if predicate(): return
        time.sleep(.1)
    raise AssertionError("timeout")
with tempfile.TemporaryDirectory() as temp:
    home=pathlib.Path(temp)
    env=dict(os.environ,HOME=temp,PATH=temp+':'+os.environ['PATH'])
    def run(*args,ok=True):
        result=subprocess.run(['bash',script,*args],env=env,text=True,capture_output=True,timeout=8)
        assert (result.returncode==0)==ok, result
        return result.stdout
    st=home/'SillyTavern'
    st.mkdir()
    (st/'package.json').write_text('{"name":"sillytavern"}')
    (st/'server.js').write_text("""
const http = require('http');
const port = +process.argv[process.argv.indexOf('--port')+1];
http.createServer((req,res)=>res.end('{"token":"fake"}'))
.listen(port,'127.0.0.1',()=>console.log('READY',process.pid));
""")
    cfg=home/'Linger/config'
    cfg.mkdir(parents=True)
    runtime=home/"Linger/runtime"
    runtime.mkdir()
    (runtime/"checked").write_text(str(int(time.time())))
    with socket.socket() as s:
        s.bind(('127.0.0.1',0))
        port=s.getsockname()[1]
    (cfg/'port').write_text(str(port))
    (cfg/'package').write_text("org.chromium.webapk.test")
    stub=home/'am'
    stub.write_text('#!/bin/sh\necho "$@" >> "$HOME/opened"\n')
    stub.chmod(0o700)
    assert '未启动' in run('status')
    run('stop',ok=False)
    t=pexpect.spawn('bash',[script],env=env,encoding='utf8',timeout=8)
    try:
        t.expect('› ')
        t.sendline('1')
        t.expect(r'READY (\d+)')
        first=t.match.group(1)
        print('started',first,run('status'),flush=True)
        assert first in run('status')
        wait_for((home/'opened').exists)
        launcher=('start -a android.intent.action.MAIN -c android.intent.category.LAUNCHER '
                  '-f 0x10200000 -n org.chromium.webapk.test/'
                  'org.chromium.webapk.shell_apk.h2o.H2OOpaqueMainActivity')
        assert (home/'opened').read_text().splitlines()==[launcher]
        run('quick')
        assert first in run('status')
        assert (home/'opened').read_text().splitlines()==[launcher,launcher]
        stub.write_text('#!/bin/sh\necho "$@" >> "$HOME/opened"\n'
                        'case "$*" in *action.MAIN*) echo "Error: Activity does not exist";; esac\n')
        run('quick')
        view=f'start -a android.intent.action.VIEW -d http://127.0.0.1:{port}/ -p org.chromium.webapk.test'
        assert (home/'opened').read_text().splitlines()==[launcher]*3+[view]
        run('restart')
        t.expect(r'READY (\d+)')
        assert first!=t.match.group(1)
        run('stop')
        t.expect('› ')
        assert '未启动' in run('status')
        t.sendline('1')
        t.expect('READY')
        t.sendcontrol('c')
        t.expect('› ')
        assert '未启动' in run('status')
        t.sendline('0')
        t.expect(pexpect.EOF)
    finally:
        t.close(force=True)
    print('PASS: menu, WebAPK intent, duplicate, restart, stop, Ctrl+C')
    ext=subprocess.Popen(['node','server.js','--port',str(port)],cwd=st,env=env,stdout=subprocess.PIPE)
    try:
        assert b'READY' in ext.stdout.readline()
        assert '外部' in run('status')
        run('quick')
        run('stop',ok=False)
        assert ext.poll() is None
    finally:
        ext.terminate()
        ext.wait()
    print('PASS: unmanaged server left intact')
    stub.write_text('#!/bin/sh\necho "Error: Activity not started"\n')
    fallback=home/'termux-open-url'
    fallback.write_text('#!/bin/sh\necho "$1" > "$HOME/fallback"\n')
    fallback.chmod(0o700)
    quick=pexpect.spawn('bash',[script,'quick'],env=env,encoding='utf8',timeout=8)
    try:
        quick.expect('READY')
        wait_for((home/'fallback').exists)
        assert str(port) in (home/'fallback').read_text()
        run('stop')
        quick.expect(pexpect.EOF)
    finally:
        quick.close(force=True)
    with socket.socket() as blocker:
        blocker.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1)
        blocker.bind(('127.0.0.1',port))
        blocker.listen()
        assert '占用' in run('start',ok=False)
    print('PASS: desktop quick, browser fallback, occupied port')
    # Both startup routes should open the UI even if ownership probes fail.
    # Stop/restart from such a session must still be refused.
    locked=home/'restricted.sh'
    locked.write_text(pathlib.Path(script).read_text().replace('owned() {','owned() { return 1;'))
    stub.write_text('#!/bin/sh\necho "$@" >> "$HOME/opened"\n')
    for mode in ['start','quick']:
        (home/'opened').unlink(missing_ok=True)
        app=pexpect.spawn('bash',[str(locked),mode],env=env,encoding='utf8',timeout=8)
        try:
            app.expect('READY')
            app.expect('已发送打开请求')
            assert (home/'opened').read_text().splitlines()==[launcher]
            for action in ['stop','restart']:
                assert subprocess.run(['bash',str(locked),action],env=env,capture_output=True).returncode!=0
            app.sendcontrol('c')
            app.expect(pexpect.EOF)
        finally:
            app.close(force=True)
    print('PASS: menu start and shortcut with restricted process information')
