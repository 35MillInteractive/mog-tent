from pathlib import Path
import zlib, json, os, hashlib, tempfile, subprocess, re, configparser, struct

LAYER='MogTent'
def require(test, message):
    if not test: raise RuntimeError(message)
def sha(data):return hashlib.sha256(data).hexdigest()
def guard():
    if os.name=='nt':
        rows=subprocess.check_output(['tasklist.exe','/fo','csv','/nh'],creationflags=subprocess.CREATE_NO_WINDOW)
        for line in rows.lower().splitlines():
            require(line.split(b'",')[0].strip(b'"') not in (b'pol.exe',b'xiloader.exe',b'xi_map.exe',b'xi_world.exe',b'xi_connect.exe',b'xi_search.exe',b'xi_profile.exe',b'xi_zone.exe'),'Close the game and stop the server before changing Mog Tent.')
def normal(p):
    require(p.is_absolute() and p.resolve()==p.absolute(),'Unexpected linked path '+str(p))
    return p
def getpaths(ctx):
    ash=Path(ctx.ashita_dir)
    root=normal(ash/'polplugins/DATs')
    ini=normal(ash/'config/pivot/pivot.ini')
    original=ini.read_bytes()
    c=configparser.ConfigParser(interpolation=None)
    c.read_string(original.decode('utf-8-sig'))
    require(Path(c.get('settings','root_path')).resolve()==root.resolve(),'Unexpected Pivot root')
    items=list(c.items('overlays'))
    require(all(str(i)==k for i,(k,v) in enumerate(items)),'Unexpected Pivot order')
    names=[name for k,name in items]
    return root,ini,original,names
def sync(ctx,ini,original,names,enable):
    # Edit just our line. Do not roll back later changes to other mods on removal.
    have=[i for i,v in enumerate(names) if v.casefold()==LAYER.casefold()]
    if bool(have)==enable:return
    lines=original.splitlines(keepends=True)
    start=next(i for i,l in enumerate(lines) if l.strip().lower()==b'[overlays]')
    newline=b'\r\n' if b'\r\n' in original else b'\n'
    last=start
    idx=0
    for i in range(start+1,len(lines)):
        if lines[i].strip().startswith(b'['): break
        if re.match(rb'^\s*\d+\s*=',lines[i]):
            last=i
            if not enable:
                if idx in have: lines[i]=b''
                else: lines[i]=re.sub(rb'^\s*\d+',str(idx-sum(x<idx for x in have)).encode(),lines[i])
            idx+=1
    require(idx==len(names),'Unexpected Pivot format')
    if enable:
        if not lines[last].endswith(b'\n'):lines[last]+=newline
        lines.insert(last+1,f'{idx}={LAYER}'.encode()+newline)
    require(ini.read_bytes()==original,'Pivot changed during test install')
    ctx.backup_file(str(ini))
    tmp=ini.with_name('mogtent-pivot.tmp')
    with tmp.open('xb') as out:out.write(b''.join(lines))
    os.replace(tmp,ini)
    expected=[n for n in names if n.casefold()!=LAYER.casefold()]+([LAYER] if enable else [])
    require(getpaths(ctx)[3]==expected,'Pivot verification failed')
    ctx.journal.pop(str(ini),None)

def startup(ctx,enable):
    # Follow Forever's primary profile selection. Never load into dualbox.
    folder=normal(Path(ctx.ashita_dir)/'scripts')
    script=normal(folder/'phoenixsolo.txt')
    if not script.is_file():script=normal(folder/'xiforever.txt')
    if not enable and not script.exists():return
    raw=script.read_bytes()
    lines=raw.splitlines(True)
    marker=b'# MogTent managed startup'
    load=b'/load MogCamp'
    newline=b'\r\n' if b'\r\n' in raw else b'\n'
    # Remove only managed lines, leaving user-written commands alone.
    result=[]
    owned=False
    for line in lines:
        if line.strip()==marker:
            owned=True
            continue
        if not (owned and line.strip().lower()==load.lower()):
            result.append(line)
        owned=False
    if enable:
        require(not any(re.match(rb'^\s*/(?:addon\s+)?load\s+(?:mogsquare|mogdeck)\b',line,re.I) for line in result),
                'MogSquare or MogDeck startup conflict')
        if not any(re.match(rb'^\s*/load\s+mogcamp\b',line,re.I) for line in result):
            pos=next((i+1 for i,line in enumerate(result) if line.strip().lower()==b'/load addons' and line.endswith(b'\n')),0)
            if not pos and raw.startswith(b'\xef\xbb\xbf'):
                pos=1
                require(result[0].endswith(b'\n'),'Unexpected boot script format')
            result[pos:pos]=[marker+newline,load+newline]
    updated=b''.join(result)
    if updated==raw:return
    require(script.read_bytes()==raw,'Boot script changed while configuring Mog Tent')
    ctx.backup_file(str(script))
    tmp=script.with_name('mogtent-startup.tmp')
    with tmp.open('xb') as f:f.write(updated)
    os.replace(tmp,script)
    require(script.read_bytes()==updated,'Startup verification failed')
    ctx.journal.pop(str(script),None)

def retire(ctx,root,srv,old):
    # Up to 0.2.17 a permanent test tent stood in South Gustaberg: a zone file of ours and a path file with its walls.
    # Both go. Only our own files are touched. A failed update brings them back.
    zone=normal(root/LAYER/'ROM/0/124.DAT')
    nav=normal(srv/'navmeshes/South_Gustaberg.nav')
    entry=ctx.journal.get(str(zone))
    if zone.is_file() and sha(zone.read_bytes()) in {entry['installed_sha'] if entry else None,*old['zone']}:
        ctx.backup_file(str(zone))
        zone.unlink()   # its folder stays: after a failed update the launcher copies the file back into it
        ctx.log('The old test tent in South Gustaberg is gone.')
    require(not zone.exists(),'External edit at '+str(zone))
    entry=ctx.journal.get(str(nav))
    if nav.is_file() and sha(nav.read_bytes()) in {entry['installed_sha'] if entry else None,old['nav']}:
        source=Path(entry['backup']) if entry and entry['backup'] else None
        require(source and source.is_file() and sha(source.read_bytes())==old['stocknav'],'No matching original nav backup')
        ctx.backup_file(str(nav))
        tmp=nav.with_name(nav.name+'.modnew')
        tmp.write_bytes(source.read_bytes())
        os.replace(tmp,nav)
        require(sha(nav.read_bytes())==old['stocknav'],'Path file not restored')
    # Any other path file came from Forever or from the player. It stays, and it is not ours any more.
    for path in (zone,nav):
        ctx.journal.pop(str(path),None)
        ctx.state.pop(str(path),None)

def install(ctx):
    guard()
    home=Path(ctx.mod_dir)
    ash=Path(ctx.ashita_dir)
    srv=Path(ctx.server_dir)
    require(srv.resolve()==(ash.parent/'server').resolve(),'MogCamp needs the standard sibling server and Ashita folders')
    game=normal(Path(ctx.game_dir))
    root,ini,original,names=getpaths(ctx)
    layers=[normal(root/n) for n in names if n.casefold()!=LAYER.casefold()]
    require(all(p.is_relative_to(root) for p in layers),'Unexpected overlay folder')
    meta=json.loads((home/'verified.json').read_text())
    module=normal(srv/'modules/mogtent/mogtent.lua')
    plugin=normal(ash/'plugins/MogCamp.dll')
    # Campfire scenes for Squad Chatter. It only reads them when it is installed too.
    scenes=[normal(ash/'squadchatter-packs/mogtent'/n) for n in meta['scenes']]
    targets=[module,plugin,*scenes]
    for key,body,slope in meta['styles']:
        for mid,num,pin,digest in (body,slope):
            rel=f'ROM/156/{num}.DAT'
            require(not any((p/rel).exists() for p in layers),'Model overlay conflict '+rel)
            require(sha((game/rel).read_bytes())==pin,'Model baseline changed '+rel)
            for table,width,value in [('VTABLE.DAT',1,1),('FTABLE.DAT',2,156*128+num)]:
                data=next((p/table).read_bytes() for p in layers+[game] if (p/table).is_file())
                fid=mid+1300
                require(int.from_bytes(data[fid*width:(fid+1)*width],'little')==value,'Mapping changed '+rel)
            targets.append(normal(root/LAYER/rel))
    for path in targets:
        entry=ctx.journal.get(str(path))
        if entry:
            require(path.is_file() and sha(path.read_bytes())==entry['installed_sha'],'External edit at '+str(path))
        else:
            require(not path.exists(),'Other file at '+str(path))
    def unpack(name):
        return zlib.decompress((home/name).read_bytes())
    def build(base,role,cloth=None,key=None):
        art=unpack(role+'.mesh')
        chunks=[]
        for kind,*args in meta[role]:
            if kind=='cloth': chunks.append(cloth)
            elif kind=='art': chunks.append(art[args[0]:sum(args)])
            else: chunks.append(base[kind:kind+args[0]])
        data=b''.join(chunks)
        return data.replace(b'mt_hearth       ',key.encode().ljust(16)) if key else data
    with tempfile.TemporaryDirectory(dir=home) as folder:
        def stage(dest,data,pin):
            require(sha(data)==pin,'Build mismatch '+dest.name)
            (Path(folder)/dest.name).write_bytes(data)
        stage(module,(home/module.name).read_bytes(),meta['server'])
        stage(plugin,(home/plugin.name).read_bytes(),meta['plugin'])
        for path in scenes:
            stage(path,(home/path.name).read_bytes(),meta['scenes'][path.name])
        donor=(game/'ROM/156/85.DAT').read_bytes()
        require(sha(donor)==meta['donor'],'Original model changed')
        for i,(key,body,slope) in enumerate(meta['styles']):
            cloth=unpack(f'cloth{i}.art')
            for role,(_,num,_,digest) in [('body',body),('slope',slope)]:
                stage(Path(f'{num}.DAT'),build(donor,role,cloth,key),digest)
        retire(ctx,root,srv,meta['old'])
        startup(ctx,True)
        for dest in targets:
            source=Path(folder)/dest.name
            ctx.install_file(str(source),str(dest))
            require(sha(dest.read_bytes())==sha(source.read_bytes()),'Copy mismatch')
            ctx.state[str(dest)]=sha(dest.read_bytes())
    sync(ctx,ini,original,names,True)
    ctx.log('Mog Tent 0.3.0 community playtest. MogCamp startup configured.')
def remove(ctx):
    guard()
    _,ini,original,names=getpaths(ctx)
    startup(ctx,False)
    sync(ctx,ini,original,names,False)


