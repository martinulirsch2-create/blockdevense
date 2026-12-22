# Baut blockdevense_neu.zip (ohne .blend und ohne Rohmodelle/Quellbilder, die das Spiel nicht lädt).
# Aufruf im Projektordner: python tools/make_zip.py
import json, os, struct, sys, urllib.parse, zipfile
import os
MD='assets/models/'
def source_stems():
    s=[]
    for f in os.listdir(MD):
        if f.endswith('.glb') and (f[0].isupper() or ' ' in f or f in ('huhn.glb','schaf.glb')):
            s.append(f[:-4])
    return s
import re
def referenced():
    """Alle res://-Pfade, die Skripte, Shader und Szenen laden: die kommen immer in die Zip."""
    refs=set()
    for t in ['scripts','shaders','main.tscn','menu.tscn','project.godot','assets']:
        paths=[t] if os.path.isfile(t) else [os.path.join(r,f) for r,_,fs in os.walk(t) for f in fs]
        for q in paths:
            if q.endswith(('.gd','.gdshader','.tscn','.tres','.godot')):
                for m in re.findall(r'res://([^"\'\n]+)', open(q,encoding='utf-8',errors='ignore').read()):
                    refs.add(m)
    return refs
REFS=referenced() - {MD+'Pfeilmanufaktur.glb'}   # nur Ersatz, falls die vereinfachte Fassung (_lod) fehlt
USED_STEMS=[r[len(MD):-4] for r in REFS if r.startswith(MD) and r.endswith('.glb') and '/' not in r[len(MD):]]   # deren entpackte Texturen braucht das Spiel
STEMS=[s for s in source_stems() if MD+s+'.glb' not in REFS]   # was das Spiel lädt, ist kein Rohmodell
# Aus deinen neuen, noch ungeprüften Modellen abgeleitet: erst nach deinem OK in die Zip (Spiel nutzt bis dahin den Ersatz)
UNVERIFIED=[]   # worker_farmer/angler/idle/mason/sawyer/fletcher/archer am 2026-12-09 freigegeben   # Präfix: Modell, .import und entpackte Texturen
def is_source(p):
    """Rohmodelle (Original-Downloads) und die daraus entpackten Texturen: nur Ausgangsmaterial für tools/, das Spiel lädt sie nicht."""
    if not p.startswith(MD) or '/' in p[len(MD):]:
        return False
    f=p[len(MD):]
    for s in STEMS:
        if f==s+'.glb' or f==s+'.glb.import' or f.startswith(s+'_'):
            return True
    return False
top=['.editorconfig','.gitattributes','.gitignore','NEUERUNGEN.md','addons','assets','export_presets.cfg','icon.svg','icon.svg.import','main.tscn','menu.tscn','project.godot','scripts','shaders','tests','tools']
files=[]; skipped=0
for t in top:
    if os.path.isfile(t): files.append(t)
    elif os.path.isdir(t):
        for r,ds,fs in os.walk(t):
            ds[:]=[d for d in ds if d!='.godot_ai_update']
            for f in fs:
                p=os.path.join(r,f).replace(os.sep,'/')
                if '.blend' in p.lower() or p.startswith('tests/tmp_') or p.endswith(('.opdownload', '.crdownload', '.part', '.bak')):   # auch halbe Downloads nicht
                    continue
                # Rohmodelle/Quellbilder (nur Ausgangsmaterial für tools/, das Spiel lädt sie nicht)
                if p in REFS or (p.endswith('.import') and p[:-7] in REFS) or any(p.startswith(MD + r + '_') for r in USED_STEMS):
                    files.append(p); continue
                if any(p.startswith(u) for u in UNVERIFIED) or is_source(p) or p.startswith('assets/source/') or (p.startswith('assets/models/') and '_Icon.' in p) or (p.startswith(MD) and '/' not in p[len(MD):] and p[len(MD)].isupper() and p.lower().endswith(('.png', '.jpg', '.jpeg', '.png.import', '.jpg.import', '.jpeg.import'))):
                    skipped+=1; continue
                files.append(p)
def slim(p):
    """.glb ohne die Bilder, die schon als eigene Datei daneben liegen (Byte für Byte gleich): die .glb verweist dann darauf.
    Nur in der Zip, die Datei im Projekt bleibt. Bilder weglassen statt Verweis geht nicht: Godot entpackt sie wegen der .import-Dateien nicht neu."""
    b=open(p,'rb').read()
    own={open(f,'rb').read():f for f in files if f.startswith(p[:-4]+'_') and f.lower().endswith(('.png','.jpg','.jpeg','.webp'))}
    n=struct.unpack('<I',b[12:16])[0]
    j=json.loads(b[20:20+n]); v=j.get('bufferViews',[])
    if not own or b[16:20]!=b'JSON': return b
    data=b[20+n+8:20+n+8+struct.unpack('<I',b[20+n:24+n])[0]]
    part=lambda i: data[v[i].get('byteOffset',0):][:v[i]['byteLength']]
    gone=set()
    for i in j.get('images',[]):
        f=own.get(part(i['bufferView'])) if 'bufferView' in i else None
        if f:
            gone.add(i.pop('bufferView')); i.pop('mimeType',None)
            i['uri']=urllib.parse.quote(os.path.basename(f))
    if not gone: return b
    out=bytearray()
    for k in range(len(v)):   # Nummern bleiben, die leeren Stücke zeigen auf den Anfang
        d=b'' if k in gone else part(k)
        v[k]['byteOffset']=0 if k in gone else len(out)
        if k in gone: v[k]['byteLength']=4
        out+=d+bytes(-len(d)%4)
    j['buffers'][0]['byteLength']=len(out)
    t=json.dumps(j,separators=(',',':'),ensure_ascii=False).encode(); t+=b' '*(-len(t)%4)
    return b'glTF'+struct.pack('<II',2,28+len(t)+len(out))+struct.pack('<I',len(t))+b'JSON'+t+struct.pack('<I',len(out))+b'BIN\0'+bytes(out)
files=[f for f in files if '__pycache__' not in f and not f.startswith('assets/ui/vorlage/')]
fs=set(files)
missing=sorted(r for r in REFS if os.path.isfile(r) and r not in fs and '*' not in r and '%' not in r)
for m in missing: print('FEHLT in Zip:', m)
tmp='blockdevense_neu.zip.tmp'
with zipfile.ZipFile(tmp,'w',zipfile.ZIP_DEFLATED,compresslevel=9) as z:
    for f in files:
        if f.endswith('.glb'): z.writestr('Blockdevense_Projekt/'+f,slim(f),zipfile.ZIP_DEFLATED,9)
        else: z.write(f,'Blockdevense_Projekt/'+f)
os.replace(tmp,'blockdevense_neu.zip')
print(len(files),'Dateien,',skipped,'Rohdateien weggelassen,', os.path.getsize('blockdevense_neu.zip')//2**20,'MB')
