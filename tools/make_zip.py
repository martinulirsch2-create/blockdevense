# Baut blockdevense_neu.zip (ohne .blend und ohne Rohmodelle/Quellbilder, die das Spiel nicht lädt).
# Aufruf im Projektordner mit dem Python von Blender (kann Bilder umrechnen; ein anderes Python packt die Bilder unverändert):
#   "C:/Program Files/Blender Foundation/Blender 5.2/5.2/python/bin/python.exe" -I tools/make_zip.py
import hashlib, json, os, struct, sys, urllib.parse, zipfile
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
    for t in ['scripts','shaders','main.tscn','menu.tscn','override.cfg','project.godot','assets']:
        paths=[t] if os.path.isfile(t) else [os.path.join(r,f) for r,_,fs in os.walk(t) for f in fs]
        for q in paths:
            if q.endswith(('.gd','.gdshader','.tscn','.tres','.godot')) and not q.endswith('warm_list.gd'):   # Vorladeliste zählt nicht: sonst blieben ihre Bilder groß
                for m in re.findall(r'res://([^"\'\n]+)', open(q,encoding='utf-8',errors='ignore').read()):
                    refs.add(m)
    return refs
REFS=referenced() - {MD+'Pfeilmanufaktur.glb'}   # nur Ersatz, falls die vereinfachte Fassung (_lod) fehlt
USED_STEMS=[r[len(MD):-4] for r in REFS if r.startswith(MD) and r.endswith('.glb') and '/' not in r[len(MD):]]   # deren entpackte Texturen braucht das Spiel
STEMS=[s for s in source_stems() if MD+s+'.glb' not in REFS]+['baum_birke','baum_fichte']   # was das Spiel lädt, ist kein Rohmodell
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
top=['.editorconfig','.gitattributes','.gitignore','NEUERUNGEN.md','addons','assets','export_presets.cfg','icon.svg','icon.svg.import','main.tscn','menu.tscn','override.cfg','project.godot','scripts','shaders','tests','tools']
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
def glb(p):
    b=open(p,'rb').read(); n=struct.unpack('<I',b[12:16])[0]
    return b,n,json.loads(b[20:20+n])
CACHE='.godot/zip_cache/'   # umgerechnete Bilder, damit das nächste Packen schnell geht
def smaller(files):
    """Bilder der Modelle nur in der Zip sparsamer speichern: Farbe und Rauheit als WebP 90, Reliefkarten als JPEG 90 ohne Farbunterabtastung.
    Gibt {Datei: (neuer Name, Inhalt)}. Nur Bilder, auf die eine .glb verweist und die kein Skript beim Namen nennt."""
    try: import OpenImageIO as oiio
    except ImportError:
        print('Hinweis: ohne OpenImageIO (Python von Blender) bleiben die Bilder groß'); return {}
    from concurrent.futures import ThreadPoolExecutor
    fs=set(files); normal={}
    for g in files:
        if not g.endswith('.glb'): continue
        b,n,j=glb(g); data=b[28+n:]; v=j.get('bufferViews',[])
        own={open(f,'rb').read():f for f in files if f.startswith(g[:-4]+'_') and f.lower().endswith(('.png','.jpg','.jpeg'))}
        rel={j['textures'][m['normalTexture']['index']].get('source') for m in j.get('materials',[]) if 'normalTexture' in m}
        for k,i in enumerate(j.get('images',[])):
            if 'bufferView' in i:
                w=v[i['bufferView']]; f=own.get(data[w.get('byteOffset',0):][:w['byteLength']])
            else: f=os.path.dirname(g)+'/'+urllib.parse.unquote(i.get('uri',''))
            if f in fs: normal[f]=normal.get(f,False) or k in rel
    def one(f):
        raw=open(f,'rb').read(); nor=normal[f]; name=os.path.splitext(f)[0]+('.jpg' if nor else '.webp')
        if len(raw)<150000 or f in REFS or f+'.import' not in fs or (name!=f and os.path.exists(name)): return None
        c=CACHE+hashlib.sha1(raw).hexdigest()+('_n90.jpg' if nor else '_c90.webp')
        if not os.path.isfile(c):
            a=oiio.ImageBuf(f).get_pixels(oiio.UINT8)
            if a.shape[2]==1: return None
            if a.shape[2]==4:
                if a[...,3].min()<255: return None   # Blätter mit Durchsicht bleiben, wie sie sind
                a=a[...,:3]
            a=a.copy(); s=oiio.ImageSpec(a.shape[1],a.shape[0],3,oiio.UINT8)
            s.attribute('Compression','jpeg:90' if nor else 'webp:90')
            if nor: s.attribute('jpeg:subsampling','4:4:4')
            t=c[:-5]+os.path.basename(f)+'.tmp'+os.path.splitext(c)[1]; o=oiio.ImageOutput.create(t)
            assert o and o.open(t,s) and o.write_image(a) and o.close(), f
            try: os.replace(t,c)
            except PermissionError: os.remove(t)   # gleiches Bild unter zwei Namen: das andere war schneller
        d=open(c,'rb').read()
        return (f,(name,d)) if len(d)<0.8*len(raw) else None
    os.makedirs(CACHE,exist_ok=True)
    with ThreadPoolExecutor(6) as ex: return dict(x for x in ex.map(one,sorted(normal)) if x)
def moved_import(f,new):
    """Die .import-Datei zum neuen Bildnamen (Einstellungen und Kennung bleiben)."""
    md=lambda p: hashlib.md5(('res://'+p).encode()).hexdigest()
    t=open(f+'.import',encoding='utf-8',newline='').read()
    return t.replace(os.path.basename(f),os.path.basename(new)).replace(md(f),md(new))
def slim(p):
    """.glb ohne die Bilder, die schon als eigene Datei daneben liegen (Byte für Byte gleich): die .glb verweist dann darauf.
    Nur in der Zip, die Datei im Projekt bleibt. Bilder weglassen statt Verweis geht nicht: Godot entpackt sie wegen der .import-Dateien nicht neu."""
    b=open(p,'rb').read()
    own={open(f,'rb').read():f for f in files if f.startswith(p[:-4]+'_') and f.lower().endswith(('.png','.jpg','.jpeg','.webp'))}
    n=struct.unpack('<I',b[12:16])[0]
    j=json.loads(b[20:20+n]); v=j.get('bufferViews',[])
    if b[16:20]!=b'JSON': return b
    data=b[20+n+8:20+n+8+struct.unpack('<I',b[20+n:24+n])[0]]
    part=lambda i: data[v[i].get('byteOffset',0):][:v[i]['byteLength']]
    gone=set(); ext=False
    for i in j.get('images',[]):
        f=own.get(part(i['bufferView'])) if 'bufferView' in i else None
        if f:
            gone.add(i.pop('bufferView')); i.pop('mimeType',None)
            i['uri']=urllib.parse.quote(os.path.basename(SMALL[f][0] if f in SMALL else f))
        elif 'uri' in i:
            f=os.path.dirname(p)+'/'+urllib.parse.unquote(i['uri'])
            if f in SMALL: i['uri']=urllib.parse.quote(os.path.basename(SMALL[f][0])); ext=True
    if not gone and not ext: return b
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
SMALL=smaller(files)
print(len(SMALL),'Bilder verkleinert,',sum(os.path.getsize(f)-len(d[1]) for f,d in SMALL.items())//2**20,'MB gespart')
tmp='blockdevense_neu.zip.tmp'
with zipfile.ZipFile(tmp,'w',zipfile.ZIP_DEFLATED,compresslevel=9) as z:
    for f in files:
        if f.endswith('.glb'): z.writestr('Blockdevense_Projekt/'+f,slim(f),zipfile.ZIP_DEFLATED,9)
        elif f in SMALL: z.writestr('Blockdevense_Projekt/'+SMALL[f][0],SMALL[f][1],zipfile.ZIP_STORED)
        elif f.endswith('.import') and f[:-7] in SMALL and SMALL[f[:-7]][0]!=f[:-7]: z.writestr('Blockdevense_Projekt/'+SMALL[f[:-7]][0]+'.import',moved_import(f[:-7],SMALL[f[:-7]][0]))
        elif f=='scripts/warm_list.gd':   # Vorladeliste: neue Bildnamen eintragen
            t=open(f,encoding='utf-8').read()
            for k,d in SMALL.items(): t=t.replace('"res://'+k+'"','"res://'+d[0]+'"')
            z.writestr('Blockdevense_Projekt/'+f,t)
        else: z.write(f,'Blockdevense_Projekt/'+f)
os.replace(tmp,'blockdevense_neu.zip')
print(len(files),'Dateien,',skipped,'Rohdateien weggelassen,', os.path.getsize('blockdevense_neu.zip')//2**20,'MB')
