"""Supply an unmodified 0.1.0 checkout as argv[1]. All HOME paths are disposable."""
import os, fcntl, tempfile, sys, subprocess
from pathlib import Path

old=Path(sys.argv[1]).resolve()/'setup.cjs'
new=Path(__file__).resolve().parents[1]/'setup.cjs'
for scenario in ['normal','other','destination','link','busy','modified','interrupted','added','no-rc']:
    with tempfile.TemporaryDirectory() as d:
        h=Path(d)
        env=dict(os.environ,HOME=d,LINGER_WEBAPK='org.chromium.webapk.demo')
        def invoke(script,*args,ok=True):
            r=subprocess.run(['node',str(script),*args],env=env,text=True,capture_output=True)
            assert (r.returncode==0)==ok,(scenario,r.stdout,r.stderr)
        rc=h/'.bashrc'
        before=f'''alias original="echo hello"
#eralink_autostart
# 随行终端 (Eralink) 自动启动
cd "{h}" && bash "{h}/eralink/core.sh"
cd "{h}"

#eralink_autostart_end
export KEEP=yes
'''
        if scenario!='no-rc': rc.write_text(before)
        invoke(old)
        installed=rc.read_text()
        widget=h/'.shortcuts/Linger'
        run=h/'.local/state/linger'
        run.mkdir(parents=True)
        owner=run/'owner.lock'
        owner.touch()
        app=h/'.local/share/linger'
        cfg=h/'.config/linger'
        opts={'port':'8123','auto':'off','path':'/tmp/test directory','package':'org.chromium.webapk.demo'}
        for key,value in opts.items(): (cfg/key).write_text(value+'\n')
        newdir=h/'Linger'
        other=h/'eralink'
        other.mkdir()
        keep=[other/'core.sh', h/'install.sh',h/'.shortcuts/other']
        if scenario=='other': keep.extend([h/'.local/share/other',cfg/'user.txt',run/'note',app/'notes',h/'.config/custom'])
        if scenario=='destination':
            newdir.mkdir()
            keep.append(newdir/'personal')
        if scenario=='link':
            (cfg/'port').unlink()
            (cfg/'port').symlink_to(h/'install.sh')
        if scenario=='modified': keep.append(app/'linger.sh')
        for f in keep: f.write_text('preserve')
        if scenario=='busy':
            with owner.open() as f:
                fcntl.flock(f,fcntl.LOCK_EX|fcntl.LOCK_NB)
                invoke(new,ok=False)
                assert not newdir.exists()
        if scenario in ['destination','link','modified']:
            invoke(new,ok=False)
            assert rc.read_text()==installed and (app/'original').read_text()==before
        else:
            if scenario=='added': rc.write_text(installed+'export LATER=1\n')
            if scenario=='interrupted':
                # Simulate failure immediately before switching .bashrc.
                probe=h/'fault.cjs'
                probe.write_text(new.read_text().replace('if(read(rc)!==after) write(rc,after);','throw Error("interrupted");'))
                (h/'linger.sh').write_bytes((new.parent/'linger.sh').read_bytes())
                invoke(probe,ok=False)
                assert rc.read_text()==installed and (app/'original').exists()
            invoke(new)
            assert 'Linger/linger.sh' in widget.read_text() and 'Linger/linger.sh' in rc.read_text()
            assert (newdir/'backups/original').read_text()==('' if scenario=='no-rc' else before)
            assert not (app/'linger.sh').exists() and not (cfg/'package').exists() and not owner.exists()
            if scenario!='other': assert not (h/'.local').exists() and not (h/'.config').exists()
            env['LINGER_WEBAPK']='org.chromium.webapk.other'
            invoke(new)
            for key,value in opts.items(): assert (newdir/'config'/key).read_text()==value+'\n'
            invoke(newdir/'setup.cjs','undo')
            if scenario=='no-rc': assert not rc.exists()
            else: assert rc.read_text()==before+('export LATER=1\n' if scenario=='added' else '')
        for f in keep: assert f.read_text()=='preserve'
        print('PASS:',scenario)
