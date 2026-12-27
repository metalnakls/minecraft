import Foundation
import CryptoKit

let fm = FileManager.default
func digest(_ bytes:Data)->String { SHA256.hash(data:bytes).map{String(format:"%02x",$0)}.joined() }
func mkdir(_ u:URL)throws { try fm.createDirectory(at:u,withIntermediateDirectories:true) }
func text(_ u:URL)->String? { try? String(contentsOf:u,encoding:.utf8) }
func put(_ data:Data,_ u:URL)throws {
    try mkdir(u.deletingLastPathComponent())
    try data.write(to:u,options:.atomic)
}
func exists(_ u:URL)->Bool { fm.fileExists(atPath:u.path) || (try? fm.destinationOfSymbolicLink(atPath:u.path)) != nil }
struct Failure: LocalizedError {
    var errorDescription:String?
    init(_ message:String){errorDescription=message}
}
struct Receipt: Codable {
    var tag=""
    var settings=[String:[String:String]]()
    var files=[String:String]()
    var overrides=Set<String>()
}

func pairs(_ content:String,_ sep:Character)->[String:String] {
    var result=[String:String]()
    for line in content.split(separator:"\n") where !line.hasPrefix("#") {
        if let i=line.firstIndex(of:sep) {
            result[String(line[..<i])] = String(line[line.index(after:i)...])
        }
    }
    return result
}

func mergePacks(_ current:String,_ old:String,_ new:String)->String? {
    func list(_ s:String)->[String]? { try? JSONDecoder().decode([String].self,from:Data(s.utf8)) }
    guard let c=list(current),let a=list(old),let b=list(new) else{return nil}
    let keep=c.filter{ !a.contains($0) || b.contains($0) }
    let added=b.filter{ !a.contains($0) && !keep.contains($0) }
    return (try? JSONEncoder().encode(keep+added)).map{String(decoding:$0,as:UTF8.self).replacingOccurrences(of:"\\/",with:"/")}
}

func linked(_ root:URL,_ path:String)->Bool {
    var part=root
    for name in path.split(separator:"/") {
        part.appendPathComponent(String(name))
        if (try? fm.destinationOfSymbolicLink(atPath:part.path)) != nil{return true}
    }
    return false
}

// An older installer sometimes installed these files without listing them in
// the receipt. Adopt only exact, known shipped bytes. All other edits stay local.
private func legacyFiles(_ source:URL)throws->[String:String] {
    let url=source.deletingLastPathComponent().appendingPathComponent("profile-legacy.json")
    guard exists(url) else{return [:]}
    return try JSONDecoder().decode([String:String].self,from:Data(contentsOf:url))
}

private func managedCode(_ path:String)->Bool {
    path.hasPrefix("native/") && (path.hasSuffix(".dylib") ||
        path.hasSuffix("/horizon-mod.toml") || path.hasSuffix("/.managed"))
}

func syncProfile(_ source:URL,_ root:URL,_ tag:String,checkOnly:Bool=false)throws {
    let receipt=root.appendingPathComponent(".mcr-release.json")
    guard !linked(root,receipt.lastPathComponent) else{throw Failure("The release receipt is a link.")}
    let old = exists(receipt) ? try JSONDecoder().decode(Receipt.self,from:Data(contentsOf:receipt)) : Receipt()
    guard old.tag != tag else{return}
    let legacy=try legacyFiles(source)
    var next=Receipt()
    next.tag=tag
    next.overrides=old.overrides
    let files=try fm.subpathsOfDirectory(atPath:source.path).filter{
        (try? source.appendingPathComponent($0).resourceValues(forKeys:[.isRegularFileKey]).isRegularFile)==true
    }
    // Validate the entire merge before changing even one file. Keep large
    // assets on disk until the corresponding operation actually runs.
    var changes=[() throws -> Void]()
    for path in Set(files).union(old.files.keys).union(old.settings.keys).sorted() {
        if path.hasPrefix("resourcepacks/Painted Pixels v6/") || path.hasPrefix("resourcepacks/FreshAnimations_") {continue}
        let src=source.appendingPathComponent(path), dst=root.appendingPathComponent(path)
        // A local link is itself an override. Never write through linked packs.
        guard !path.hasPrefix("/"), !path.split(separator:"/").contains(".."),
              !linked(source,path) else{throw Failure("Invalid defaults path: "+path)}
        if linked(root,path) {
            if managedCode(path) && exists(src){throw Failure("Linked native mod file: "+path)}
            continue
        }
        let config = !path.contains("/") && path.hasSuffix(".txt") || path.hasSuffix(".properties") && path.hasPrefix("config/") || path.hasPrefix("shaderpacks/.horizon-options/")
        if config {
            let sep:Character=path.contains("/") ? "=" : ":"
            var previous=old.settings[path] ?? [:]
            var defaults=pairs(exists(src) ? try String(contentsOf:src,encoding:.utf8) : "",sep)
            if path=="options.txt" {
                // A missing default used to delete progress matching an older receipt.
                for key in ["tutorialStep","skipMultiplayerWarning","joinedFirstServer","onboardAccessibility"] {
                    previous.removeValue(forKey:key)
                    defaults.removeValue(forKey:key)
                }
            }
            let original=exists(dst) ? try String(contentsOf:dst,encoding:.utf8) : ""
            let current=pairs(original,sep)
            var result=current
            for k in Set(previous.keys).union(defaults.keys) {
                if ["fullscreen","exclusiveFullscreen","fullscreenResolution"].contains(k){continue}
                let id=path+"#"+k
                if k=="resourcePacks",let c=current[k],let a=previous[k],let b=defaults[k],c != a,
                   let merged=mergePacks(c,a,b) { result[k]=merged;continue }
                if next.overrides.contains(id){continue}
                if current[k] != previous[k] && current[k] != defaults[k] {
                    next.overrides.insert(id)
                } else {result[k]=defaults[k]}
            }
            next.settings[path]=defaults
            if current != result {
                let lines=original.split(separator:"\n").compactMap { line -> String? in
                    guard !line.hasPrefix("#"),let i=line.firstIndex(of:sep) else{return String(line)}
                    let key=String(line[..<i]);return result.removeValue(forKey:key).map{key+String(sep)+$0}
                }
                let extra=result.keys.sorted().map{$0+String(sep)+result[$0]!}
                let data=Data(((lines+extra).joined(separator:"\n")+"\n").utf8)
                changes.append {try put(data,dst)}
            }
        } else {
            let new=exists(src) ? try digest(Data(contentsOf:src,options:.mappedIfSafe)) : nil
            next.files[path]=new
            let local=exists(dst) ? try digest(Data(contentsOf:dst,options:.mappedIfSafe)) : nil
            let adopted=local != nil && old.files[path]==nil && legacy[path]==local
            if adopted || (path.hasPrefix("native/") && local != nil &&
                (local==old.files[path] || local==new)) {
                next.overrides.remove(path)
            }
            if local == new {continue}
            if next.overrides.contains(path) || (!adopted && local != old.files[path]) {
                if managedCode(path) && local != nil && new != nil {
                    throw Failure("A modified native mod conflicts with this update: "+path)
                }
                next.overrides.insert(path)
                continue
            }
            if new != nil {
                changes.append {try put(Data(contentsOf:src,options:.mappedIfSafe),dst)}
            } else if local != nil {changes.append {try fm.removeItem(at:dst)}}
        }
    }
    if checkOnly{return}
    for apply in changes {try apply()}
    try put(try JSONEncoder().encode(next),receipt)
}

func linkWorlds(_ data:URL,_ java:URL)throws {
    let target=data.appendingPathComponent("saves")
    for path in ["home/Fabric 26.3/saves","saves"] {
        let source=java.appendingPathComponent(path)
        guard exists(source) else {continue}
        if !exists(target) {try fm.createSymbolicLink(at:target,withDestinationURL:source);return}
        if (try? fm.destinationOfSymbolicLink(atPath:target.path)) != nil{return}
        for world in try fm.contentsOfDirectory(at:source,includingPropertiesForKeys:nil)
            where exists(world.appendingPathComponent("level.dat")) {
            let link=target.appendingPathComponent(world.lastPathComponent)
            if !exists(link){try fm.createSymbolicLink(at:link,withDestinationURL:world)}
        }
        return
    }
}

// Limit the opt-in reset to visual parameters. Unknown keys and settings
// controlling resolution, sampling, shadows, reflections or FPS stay local.
private let styleKeys = Set("""
look ev exposure hdrSceneBrightness fog.sigma fog.coverage fog.lid fog.burnOff fog.type fog.base fog.hazeResidual
fantasy.paintedSky fantasy.painterly fantasy.brush clouds.shadowStrength clouds.stormDeck clouds.stormHorizon
clouds.stormCells clouds.alto clouds.density clouds.thickness clouds.wind water.color water.clarity waterWaves
waterReflect water.falls water.torchCaustics skyRose glossy caveFog user.shadowSoftness user.godrays user.sunLight
user.moonLight user.skyLight user.nightEv user.saturation user.contrast user.vibrance user.temperature user.tint
user.purkinje user.autoExposure user.exposureSpeed user.bloom user.vignette user.haze user.mist user.morningMist
user.cloudCoverage user.clearDays user.cloudOpacity user.glint user.caustics user.foam user.refraction
user.netherFog user.netherFogGlow user.netherLight user.lavaGlow user.endFog user.endLight user.endSky
user.leafWind user.distanceHaze user.wetness
""".split(whereSeparator: { $0.isWhitespace }).map { "mcopt.shade." + $0 })

func replacingStyle(_ current:String, with defaults:String) -> String {
    func style(_ line:Substring) -> Bool {
        guard let i=line.firstIndex(of:"=") else {return false}
        return styleKeys.contains(String(line[..<i]).trimmingCharacters(in:.whitespaces))
    }
    let keep=current.split(separator:"\n",omittingEmptySubsequences:false).filter{!style($0)}
    let desired=defaults.split(separator:"\n").filter(style)
    var result=keep.joined(separator:"\n")
    if !desired.isEmpty {
        if !result.isEmpty && !result.hasSuffix("\n") {result+="\n"}
        result+=desired.joined(separator:"\n")+"\n"
    }
    return result
}

private struct StyleChange: Codable {
    let before:[String:String]
    let after:[String:String]
    let restoring:Bool
}

func changeShaderStyle(_ defaults:URL,_ root:URL,restore:Bool)throws {
    let paths=["config/mcopt.properties","shaderpacks/.horizon-options/metal_scene.txt"]
    let journal=".mcr-shader-style.json"
    for path in paths+[journal] where linked(root,path) {throw Failure("Linked shader profile: "+path)}
    let history=root.appendingPathComponent(journal)
    var records=exists(history) ? try JSONDecoder().decode([StyleChange].self,from:Data(contentsOf:history)) : []
    let last=records.last
    if restore && last?.restoring != false {throw Failure("No shader style reset to undo.")}
    var before=[String:String](), after=[String:String]()
    for path in paths {
        let file=root.appendingPathComponent(path)
        let current=exists(file) ? try String(contentsOf:file,encoding:.utf8) : ""
        let base=restore ? (last?.before[path] ?? "") :
            try String(contentsOf:defaults.appendingPathComponent(path),encoding:.utf8)
        before[path]=current
        after[path]=replacingStyle(current,with:base)
    }
    if before==after {print("Shader style is already current.");return}
    records.append(StyleChange(before:before,after:after,restoring:restore))
    try put(JSONEncoder().encode(records),history)
    guard try JSONDecoder().decode([StyleChange].self,from:Data(contentsOf:history)).last?.before==before
        else {throw Failure("Could not verify shader history.")}
    do {
        for path in paths where before[path] != after[path] {
            let file=root.appendingPathComponent(path)
            try put(Data(after[path]!.utf8),file)
            guard text(file)==after[path] else {throw Failure("Could not verify "+path)}
        }
    } catch {
        for path in paths where before[path] != after[path] {
            try put(Data(before[path]!.utf8),root.appendingPathComponent(path))
        }
        try put(JSONEncoder().encode(Array(records.dropLast())),history)
        throw error
    }
    print(restore ? "Previous shader style restored." : "Shader style reset to release defaults.")
}
