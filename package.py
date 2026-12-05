"""Package a tested build. Run from the rust checkout with an excluded scratch root."""
import sys, subprocess, shutil, plistlib, re, hashlib, os, json
from pathlib import Path
tag, scratch, profile, ctl, out=sys.argv[1:]
assert re.fullmatch(r'rust-[0-9]+\.[0-9]+',tag)
d,p,ctl,dest=map(Path,(scratch,profile,ctl,out))
def run(*args): subprocess.run(args,check=True)
def copy(src,dst):
    dst.parent.mkdir(parents=True,exist_ok=True)
    shutil.copyfile(src,dst)
def sha(f):return hashlib.sha256(f.read_bytes()).hexdigest()
assert subprocess.check_output(['tmutil','isexcluded',d]).startswith(b'[Excluded]')
app=d/'stage/Minecraft.app'
# Only regenerate the disposable, explicitly staged application.
assert not app.is_symlink() and d.resolve() not in [Path.home(),Path('/')]
if app.exists():
    assert (app/'Contents/Resources/import/research-lock.json').exists()
    shutil.rmtree(app)
bin=app/'Contents/MacOS';res=app/'Contents/Resources'
bin.mkdir(parents=True);res.mkdir()
source=d/'source'
copy(source/'research-lock.json',res/'import/research-lock.json')
shutil.copytree(source/'mods/horizon/src/test/java',res/'import/mods/horizon/src/test/java')
for src,key in [(ctl,'horizon-ctl'),(d/'build/fast/horizon-official','horizon-client'),(d/'build/fast/horizon-prepare','horizon-prepare')]:
    copy(src,bin/key);(bin/key).chmod(0o755)
receipt=json.loads((ctl.parent/'native-mods.json').read_text())
projects=sorted(f.parent.parent for f in (source/'mods').glob('*/src/entry.rs')
                if (f.parent.parent/'horizon-mod.toml').is_file())
assert all(row['mod'] in [m.name for m in projects] for row in receipt['libraries']), 'Unaccounted native library'
copy(ctl.parent/'native-mods.json',res/'native-mods.json')
(bin/'native-mods.json').symlink_to('../Resources/native-mods.json')
os.environ['CLANG_MODULE_CACHE_PATH']=str(d/'build/clang')
run('swiftc','-O','-target','arm64-apple-macos12.0','Profile.swift','Updates.swift','main.swift','-o',bin/'Minecraft')
run('rustc','-O','--edition=2024','bootstrap.rs','-o',bin/'game-launch')
icons=d/'stage/icons';icons.mkdir(exist_ok=True)
icon=Path('MinecraftGrassBlock.icon').resolve()
run('xcrun','actool','--compile',icons,'--platform','macosx','--minimum-deployment-target','26.0','--app-icon',icon.stem,'--output-partial-info-plist',icons/'partial.plist','--enable-icon-stack-fallback-generation=disabled',icon)
copy(icons/'Assets.car',res/'Assets.car')
info=plistlib.loads(Path('Info.plist').read_bytes())
info.update(CFBundleVersion=tag[5:],CFBundleShortVersionString=tag[5:],CFBundleIconName=plistlib.loads((icons/'partial.plist').read_bytes())['CFBundleIconName'])
assert 'CFBundleIconFile' not in info
(app/'Contents/Info.plist').write_bytes(plistlib.dumps(info))
for path in ('prepare.sh','docs/install.sh','LICENSE','THIRD_PARTY_NOTICES.md'):copy(path,res/Path(path).name)
(res/'tag').write_text(tag)
roster=Path('docs/skins')
for row in (roster/'index.txt').read_text().splitlines():
    name,model,h=row.split()
    assert re.fullmatch('[a-z0-9_]{1,16}',name) and model in ('classic','slim') and sha(roster/(name+'.png'))==h
shutil.copytree(roster,res/'skins')
defaults=res/'defaults';defaults.mkdir()
adaptive={'batteryMode':'auto','overlay':'off','guiScale':'0','debugGuiScale':'0','overrideHeight':'0','overrideWidth':'0','autoMaxFps':'true','targetFps':'0','dynamicResolution':'false','upscaling':'native','resolutionScale':'50','hdr':'auto'}
private={'fullscreen','exclusiveFullscreen','spatialGui','lastServer','soundDevice','fullscreenResolution','maxFps','joinedFirstServer'}
for key in ['options.txt','horizon-graphics.txt','horizon-mods.txt','horizon-extras.txt']:
    rows=[]
    for line in (p/key).read_text().splitlines():
        field,sep,value=line.partition(':')
        if sep and field not in private:
            assert '/Users/' not in value
            rows.append(field+':'+adaptive.get(field,value))
    (defaults/key).write_text('\n'.join(rows)+'\n')
for rel in ['shaderpacks/.horizon-options/metal_scene.txt','config/mcopt.properties','config/orthocamera.json','config/shulkerboxtooltip.json5']:
    if (p/rel).is_file():copy(p/rel,defaults/rel)
for mod in (p/'horizon-mods').glob('*.hmod'):copy(mod,defaults/'horizon-mods'/mod.name)
for path in (p/'resourcepacks').rglob('*'):
    rel=path.relative_to(p)
    if rel.parts[1]=='Painted Pixels v6' or rel.parts[1].startswith('FreshAnimations_'): continue
    assert not path.is_symlink()
    if path.is_file() and not any(c.startswith('.') for c in rel.parts):copy(path,defaults/rel)
# Authorize a separate native library by hash. The launcher installs it
# into the removable per-player native directory, outside the signed app.
revision=subprocess.check_output(['git','-C',source,'rev-parse','HEAD'],text=True).strip()
compiler=subprocess.check_output(['rustc','-V'],text=True).split()[1]
artifacts=[json.loads(line) for line in (d/'artifacts.jsonl').read_text().splitlines()]
assert artifacts[-1].get('success') and any('system-allocator' in a.get('features',[]) and a.get('target',{}).get('name')=='horizon_client' for a in artifacts)
host,=[dict(a['env']) for a in artifacts if 'HORIZON_GAME_BUILD_ID' in dict(a.get('env',[]))]
assert compiler==host['HORIZON_RUSTC_VERSION']
engine=host['HORIZON_GAME_BUILD_ID']
identity=engine+' '+compiler
deps=d/'build/fast/deps'
native=defaults/'native'
receipt.update(libraries=[],mods=[])
for mod in projects:
    package=native/'horizon-native-mods'/mod.name
    shutil.copytree(mod,package)
    manifest=package/'horizon-mod.toml'
    manifest.write_text(re.sub(r'^horizon = ".*"$','horizon = "'+engine+'"',manifest.read_text(),flags=re.M))
    lib=native/(mod.name+'.dylib')
    os.environ['NATIVE_ID']=identity
    def dep(name):
        file,=[f for a in artifacts if a.get('target',{}).get('name')==name for f in a['filenames'] if f.endswith('.rlib')]
        return name+'='+str(file)
    run('rustc','--edition=2024','-O','-A','dead_code','--crate-type','cdylib','-L','dependency='+str(deps),
        '--extern',dep('mod_api'),'--extern',dep('horizon_client_render'),mod/'src/entry.rs','-o',lib)
    run('codesign','--force','--sign','-',lib)
    receipt['libraries'].append(dict(file=lib.name,sha256=sha(lib),mod=mod.name,identity=identity))
    receipt['mods'].append(mod.name)
(res/'native-mods.json').write_text(json.dumps(receipt))
(res/'profile-revision').write_text(revision+sha(res/'native-mods.json'))
assert not list(app.rglob('*.icns'))
for path in bin.iterdir():
    if not path.is_symlink():run('codesign','--force','--sign','-',path)
run('codesign','--force','--sign','-',app)
run('codesign','--verify','--deep','--strict',app)
if os.getenv("MCR_STAGE_ONLY"):sys.exit(0)
dest.mkdir(parents=True,exist_ok=True)
archive=dest/'Minecraft-arm64.zip'
run('ditto','-c','-k','--norsrc','--keepParent',app,archive)
Path('docs/rust.txt').write_text(tag+' '+sha(archive)+'\n')
signer=os.environ['MCR_SIGN_UPDATE']
signature=subprocess.check_output([signer,'--account','metalnakls.minecraft','--disable-signing-warning','-p','docs/rust.txt'])
Path('docs/rust.sig').write_bytes(signature)
run(bin/'Minecraft','--verify-feed',Path('docs').resolve())
