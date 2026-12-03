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

func syncProfile(_ source:URL,_ root:URL,_ tag:String)throws {
    let receipt=root.appendingPathComponent(".mcr-release.json")
    let old = exists(receipt) ? try JSONDecoder().decode(Receipt.self,from:Data(contentsOf:receipt)) : Receipt()
    guard old.tag != tag else{return}
    var next=Receipt()
    next.tag=tag
    next.overrides=old.overrides
    let files=try fm.subpathsOfDirectory(atPath:source.path).filter{
        (try? source.appendingPathComponent($0).resourceValues(forKeys:[.isRegularFileKey]).isRegularFile)==true
    }
    for path in Set(files).union(old.files.keys).union(old.settings.keys).sorted() {
        if path.hasPrefix("resourcepacks/Painted Pixels v6/") || path.hasPrefix("resourcepacks/FreshAnimations_") {continue}
        let src=source.appendingPathComponent(path), dst=root.appendingPathComponent(path)
        // A local link is itself an override. Never write through linked packs.
        guard !path.hasPrefix("/"), !path.split(separator:"/").contains(".."),
            !linked(root,path) else{continue}
        let config = !path.contains("/") && path.hasSuffix(".txt") || path.hasSuffix(".properties") && path.hasPrefix("config/") || path.hasPrefix("shaderpacks/.horizon-options/")
        if config {
            let sep:Character=path.contains("/") ? "=" : ":"
            let previous=old.settings[path] ?? [:]
            let defaults=pairs(exists(src) ? try String(contentsOf:src,encoding:.utf8) : "",sep)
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
                try put(Data(((lines+extra).joined(separator:"\n")+"\n").utf8),dst)
            }
        } else {
            let bytes=exists(src) ? try Data(contentsOf:src) : nil
            let new=bytes.map(digest)
            next.files[path]=new
            if next.overrides.contains(path){continue}
            let local=exists(dst) ? try digest(Data(contentsOf:dst)) : nil
            if local == new {continue}
            if local != old.files[path]{next.overrides.insert(path);continue}
            if let bytes=bytes { try put(bytes,dst) }
            else if local != nil { try fm.removeItem(at:dst) }
        }
    }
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
