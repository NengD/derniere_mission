# Archives de Release : builds/derniere_mission_<phase>_windows.zip et _linux.tar.gz (exe/binaire + LISEZMOI.txt + CREDITS.txt).
# Usage : python tools/faire_archives.py [phase1]  (après les exports dans builds/windows et builds/linux)
import zipfile, tarfile, io, os, sys
racine = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
os.chdir(racine)
phase = sys.argv[1] if len(sys.argv) > 1 else 'phase1'
def lire(n): return open('tools/release/LISEZMOI.txt' if n == 'LISEZMOI.txt' else 'CREDITS.md', 'rb').read()
# Windows
z = 'builds/derniere_mission_' + phase + '_windows.zip'
with zipfile.ZipFile(z, 'w', zipfile.ZIP_DEFLATED, compresslevel=6) as a:
    a.write('builds/windows/derniere_mission.exe', 'derniere_mission/derniere_mission.exe')
    for n in ('LISEZMOI.txt', 'CREDITS.txt'):
        a.writestr('derniere_mission/' + n, lire(n).replace(b'\r\n', b'\n').replace(b'\n', b'\r\n'))
# Linux
t = 'builds/derniere_mission_' + phase + '_linux.tar.gz'
with tarfile.open(t, 'w:gz', compresslevel=6) as a:
    def ajout(nom, donnees=None, chemin=None, mode=0o644):
        ti = tarfile.TarInfo(nom)
        if chemin:
            ti.size = os.path.getsize(chemin); f = open(chemin, 'rb')
        else:
            ti.size = len(donnees); f = io.BytesIO(donnees)
        ti.mode = mode; ti.uid = ti.gid = 0; ti.uname = ti.gname = ''
        import time; ti.mtime = int(time.time())
        a.addfile(ti, f); f.close()
    d = tarfile.TarInfo('derniere_mission'); d.type = tarfile.DIRTYPE; d.mode = 0o755
    a.addfile(d)
    ajout('derniere_mission/derniere_mission.x86_64', chemin='builds/linux/derniere_mission.x86_64', mode=0o755)
    for n in ('LISEZMOI.txt', 'CREDITS.txt'):
        ajout('derniere_mission/' + n, lire(n).replace(b'\r\n', b'\n'))
for p in (z, t): print(p, os.path.getsize(p))
with tarfile.open(t) as a:
    for m in a.getmembers(): print(oct(m.mode), m.uname or '-', m.name)
with zipfile.ZipFile(z) as a:
    for i in a.infolist(): print(i.filename, i.file_size)
