import tempfile, os, subprocess
from pathlib import Path
src=Path(__file__).resolve().parents[1]/'setup.cjs'
with tempfile.TemporaryDirectory() as d:
    h=Path(d)
    rc=h/'.bashrc'
    def setup(*args, ok=True):
        r=subprocess.run(['node',str(src),*args],env=dict(os.environ,HOME=d),capture_output=True)
        assert (r.returncode==0)==ok,r.stderr
    setup()
    assert (h/'.shortcuts/Linger').stat().st_mode & 0o100
    setup('undo')
    assert not rc.exists()
    before=f'''alias old="echo here"
#eralink_autostart
# 随行终端 (Eralink) 自动启动
cd "{d}" && bash "{d}/eralink/core.sh"
cd "{d}"

#eralink_autostart_end
export KEEP=yes
'''
    rc.write_text(before)
    setup()
    setup()
    new=rc.read_text()
    assert 'alias old' in new and 'KEEP=yes' in new and 'eralink' not in new and new.count('>>> Linger')==1
    rc.write_text(new+'# new settings\n')
    setup('undo',ok=False)
    rc.write_text(new)
    setup('undo')
    assert rc.read_text()==before
    rc.write_text(before.replace('cd "', 'cd   "'))
    setup(ok=False)
    assert 'Linger' not in rc.read_text()
    print('PASS: fresh, legacy, repeat, restore, conflicting edits, unrecognized startup')
