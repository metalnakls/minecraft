import Foundation
import CryptoKit
import Darwin

struct Release {
    let tag:String
    let sha:String
    static let key="CVcLWiitta15Lm4GWP6NjS9D5fH1XKaCPcekfycy1gY="
    static func valid(_ tag:String)->Bool {
        tag.range(of:#"^rust-(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\z"#,options:.regularExpression) != nil
    }
    init?(_ dir:URL) {
        guard let bytes=try? Data(contentsOf:dir.appendingPathComponent("rust.txt")),
              let encoded=text(dir.appendingPathComponent("rust.sig")),
              let signature=Data(base64Encoded:encoded.trimmingCharacters(in:.whitespacesAndNewlines)),
              let key=try? Curve25519.Signing.PublicKey(rawRepresentation:Data(base64Encoded:Self.key)!),
              key.isValidSignature(signature,for:bytes) else{return nil}
        let fields=String(decoding:bytes,as:UTF8.self).trimmingCharacters(in:.whitespacesAndNewlines).components(separatedBy:" ")
        guard fields.count==2, Self.valid(fields[0]),
              fields[1].range(of:#"^[a-f0-9]{64}\z"#,options:.regularExpression) != nil else{return nil}
        tag=fields[0];sha=fields[1]
    }
    func newer(_ current:String)->Bool { tag.compare(current,options:.numeric) == .orderedDescending }
    func verified(_ dir:URL)->Bool {
        guard let archive=try? Data(contentsOf:dir.appendingPathComponent("app.zip"),options:.mappedIfSafe) else{return false}
        return digest(archive)==sha
    }
}

struct GitHubRelease: Decodable {
    struct Asset:Decodable {
        let name:String
        let size:Int
    }
    let tag_name:String
    let prerelease:Bool
    let draft:Bool
    let assets:[Asset]

    static func latest(_ data:Data)throws->GitHubRelease {
        let rows=try JSONDecoder().decode([GitHubRelease].self,from:data)
        guard let latest=rows.filter({ !$0.draft && !$0.prerelease && Release.valid($0.tag_name) })
                .max(by: { $0.tag_name.compare($1.tag_name,options:.numeric) == .orderedAscending })
        else {throw Failure("No stable Minecraft release")}
        return latest
    }
    var base:String { "https://github.com/metalnakls/minecraft/releases/download/"+tag_name+"/" }
    func manifestBase()throws->String {
        let names=Set(assets.map(\.name)).intersection(["rust.txt","rust.sig"])
        if names.isEmpty {return "https://metalnakls.github.io/minecraft/"}
        guard names.count==2 else{throw Failure("Incomplete release signature")}
        return base
    }
}

struct UpdateState:Codable {
    let phase:String
    let version:String
    let progress:Double
    let error:String
}

// The launcher execs twice. Its PID survives both transitions. A request file
// alone is never permission to install if the game died during shutdown.
final class GameExit {
    private let queue=kqueue()
    init(_ pid:pid_t)throws {
        var event=kevent(ident:UInt(pid), filter:Int16(EVFILT_PROC), flags:UInt16(EV_ADD|EV_ONESHOT),
                         fflags:NOTE_EXIT|UInt32(NOTE_EXITSTATUS), data:0, udata:nil)
        guard queue>=0, kevent(queue,&event,1,nil,0,nil)==0 else{throw Failure("Cannot observe game exit")}
    }
    deinit {close(queue)}
    func poll(milliseconds:Int)throws->Bool? {
        var event=kevent()
        var timeout=timespec(tv_sec:milliseconds/1000,tv_nsec:(milliseconds%1000)*1000000)
        let count=kevent(queue,nil,0,&event,1,&timeout)
        if count==0 || (count<0 && errno==EINTR) {return nil}
        guard count==1,event.flags & UInt16(EV_ERROR)==0,event.fflags & NOTE_EXIT != 0
        else{throw Failure("Lost game exit status")}
        return event.fflags & UInt32(NOTE_EXITSTATUS) != 0 && event.data==0
    }
}

let updates=root.appendingPathComponent("cache/updates")
let setupLock=root.appendingPathComponent(".mcr-lock")

func acquireGameLock()throws->Int32 {
    let lock=open(setupLock.path,O_CREAT|O_RDWR|O_CLOEXEC,0o600)
    guard lock>=0 else{throw Failure("Cannot open Minecraft lock")}
    guard flock(lock,LOCK_EX|LOCK_NB)==0 else {
        close(lock)
        throw Failure("Minecraft is already running.")
    }
    return lock
}

func retainGameLock(_ lock:Int32)throws {
    // Only the two exec transitions into the game inherit this descriptor.
    guard fcntl(lock,F_SETFD,0)==0 else{throw Failure("Cannot retain game lock")}
}

func verifyPayload(_ bundle:URL,_ tag:String)throws {
    let contents=bundle.appendingPathComponent("Contents")
    let resources=contents.appendingPathComponent("Resources")
    let defaults=resources.appendingPathComponent("defaults")
    let plist=try PropertyListSerialization.propertyList(from:Data(contentsOf:contents.appendingPathComponent("Info.plist")),format:nil) as? [String:Any]
    guard plist?["CFBundleIdentifier"] as? String=="tsmc.mcr",
          plist?["CFBundleShortVersionString"] as? String==String(tag.dropFirst(5)),
          text(resources.appendingPathComponent("tag"))?.trimmingCharacters(in:.whitespacesAndNewlines)==tag,
          exists(defaults.appendingPathComponent("options.txt")),
          exists(contents.appendingPathComponent("MacOS/horizon-wasm-std.wasm")),
          exists(resources.appendingPathComponent("profile-revision")),
          ["Minecraft","game-launch","horizon-client"].allSatisfy({fm.isExecutableFile(atPath:contents.appendingPathComponent("MacOS/"+$0).path)})
    else{throw Failure("Incomplete Minecraft application")}
    struct Receipt:Decodable {
        struct Library:Decodable {let file:String;let sha256:String;let mod:String;let kind:String?}
        let libraries:[Library]
        let mods:[String]
    }
    let receipt=try JSONDecoder().decode(Receipt.self,from:Data(contentsOf:resources.appendingPathComponent("native-mods.json")))
    let native=defaults.appendingPathComponent("native")
    let modIDs=receipt.libraries.filter{$0.kind != "patch"}.map(\.mod)
    guard receipt.mods.sorted()==modIDs.sorted(), Set(modIDs).count==modIDs.count,
        Set(receipt.libraries.map(\.file)).count==receipt.libraries.count else{
        throw Failure("Native mod list differs from the included libraries")
    }
    for library in receipt.libraries {
        guard !library.file.contains("/"), library.file.hasSuffix(".dylib"),
              !linked(native,library.file),
              digest(try Data(contentsOf:native.appendingPathComponent(library.file),options:.mappedIfSafe))==library.sha256
        else{throw Failure("Invalid native library")}
    }
    for id in Set(receipt.mods).union(receipt.libraries.map(\.mod)) {
        let patch=receipt.libraries.contains(where:{$0.mod==id && $0.kind=="patch"})
        let path="horizon-native-mods/"+id+(patch ? "/.managed":"/horizon-mod.toml")
        guard !id.contains("/"),id != ".",id != "..",!id.isEmpty,!linked(native,path),
              exists(native.appendingPathComponent(path))
        else{throw Failure("Missing native mod")}
    }
    let revision=text(resources.appendingPathComponent("profile-revision")) ?? tag
    try syncProfile(defaults,root,tag+"-"+revision,checkOnly:true)
}

final class UpdateSession {
    let dir:URL
    private var version=""
    init(_ id:UUID) {dir=updates.appendingPathComponent(id.uuidString)}
    func publish(_ phase:String,_ progress:Double=0,error:String="")throws {
        let state=UpdateState(phase:phase,version:version,progress:progress,error:error)
        try put(JSONEncoder().encode(state),dir.appendingPathComponent("state.json"))
    }
    static func downloadedBytes(_ file:URL)->Int? {
        // URL resource values may be cached for the lifetime of the URL.
        var metadata = stat()
        guard lstat(file.path, &metadata)==0 else{return nil}
        return Int(exactly:metadata.st_size)
    }
    func fetch(_ url:String,_ name:String,_ limit:Int)throws {
        let file=dir.appendingPathComponent(name)
        // Each attempt owns its output. Never report bytes left by a failed request.
        if exists(file) { try fm.removeItem(at:file) }
        let task=Process()
        task.executableURL=URL(fileURLWithPath:"/usr/bin/curl")
        task.arguments=["-q","--proto","=https","--proto-redir","=https","-fsSL",
                        "--connect-timeout","10","--max-time",name=="app.zip" ? "600":"30",
                        "--speed-limit","1","--speed-time","30","--max-filesize",String(limit),"-o",file.path,url]
        try task.run()
        defer {if task.isRunning {task.terminate();task.waitUntilExit()}}
        var previous=0
        while task.isRunning {
            if getppid()==1 {throw Failure("Game closed")}
            if name=="app.zip",let bytes=Self.downloadedBytes(file),bytes>previous {
                previous=bytes
                try publish("downloading",min(1,Double(bytes)/Double(limit)))
            }
            Thread.sleep(forTimeInterval:0.2)
        }
        task.waitUntilExit()
        guard task.terminationStatus==0 else{throw Failure("Download failed (curl \(task.terminationStatus))")}
        if name=="app.zip" {
            guard Self.downloadedBytes(file)==limit else{throw Failure("Incomplete update download")}
            try publish("downloading",1)
        }
    }
    // Only a digest-checked and signed candidate may supply a preparer.
    // The current game continues reading its own assets until it exits.
    func prepareCandidate(_ candidate:URL,_ tag:String)throws {
        try verifyPayload(candidate,tag)
        _ = try assets(for:candidate,interactive:false)
    }

    func check(_ current:String)throws->URL? {
        version=""
        try publish("checking")
        try fetch("https://api.github.com/repos/metalnakls/minecraft/releases?per_page=30","releases.json",4*1024*1024)
        let latest=try GitHubRelease.latest(Data(contentsOf:dir.appendingPathComponent("releases.json")))
        guard latest.tag_name.compare(current,options:.numeric) == .orderedDescending else {
            try publish("current")
            return nil
        }
        version=String(latest.tag_name.dropFirst(5))
        try publish("available")
        let base=try latest.manifestBase()
        for f in ["rust.txt","rust.sig"] { try fetch(base+f,f,512) }
        guard let release=Release(dir),release.tag==latest.tag_name,
              let asset=latest.assets.first(where:{$0.name=="Minecraft-arm64.zip"}),
              asset.size>0,asset.size<=2_147_483_648
        else{throw Failure("Missing or invalid signed release")}
        let ready=updates.appendingPathComponent(release.sha)
        let cached=Release(ready)?.tag==release.tag && release.verified(ready)
        if !cached {
            try publish("downloading")
            try fetch(latest.base+asset.name,"app.zip",asset.size)
        }
        try publish("verifying",1)
        let source=cached ? ready:dir
        let archive=source.appendingPathComponent("app.zip")
        let stage=dir.appendingPathComponent("stage")
        defer{try? fm.removeItem(at:stage)}
        let bundle=stage.appendingPathComponent("Minecraft.app")
        guard release.verified(source),
              try run("/usr/bin/ditto",["-x","-k",archive.path,stage.path])==0,
              try run("/usr/bin/codesign",["--verify","--deep","--strict",bundle.path])==0
        else{throw Failure("Invalid release archive or signature")}
        try prepareCandidate(bundle,release.tag)
        if !cached {
            if exists(ready){try fm.removeItem(at:ready)}
            try mkdir(ready)
            for name in ["app.zip","rust.txt","rust.sig"] {
                try fm.moveItem(at:dir.appendingPathComponent(name),to:ready.appendingPathComponent(name))
            }
        }
        try publish("ready",1)
        return ready
    }

    func watch(_ parent:pid_t,_ current:String)throws {
        let exit=try GameExit(parent)
        guard getppid()==parent else{return}
        let lock=open(updates.appendingPathComponent("lock").path,O_CREAT|O_RDWR|O_CLOEXEC,0o600)
        guard lock>=0 else{throw Failure("Cannot open updater lock")}
        defer{close(lock)}
        // A previous game's worker may still be cancelling its download.
        while flock(lock,LOCK_EX|LOCK_NB) != 0 {
            guard errno==EWOULDBLOCK else{throw Failure("Cannot lock updater")}
            if try exit.poll(milliseconds:200) != nil {return}
        }
        var ready:URL?
        let retry=dir.appendingPathComponent("retry")
        var failedInstall=getenv("MCR_UPDATE_FAILED") != nil
        unsetenv("MCR_UPDATE_FAILED")
        while true {
            if failedInstall {
                failedInstall=false
                try publish("failed",error:"Could not install Minecraft update")
            } else {
                do {ready=try check(current)}
                catch {try publish("failed",error:error.localizedDescription)}
            }
            while true {
                if let clean=try exit.poll(milliseconds:500) {
                    if clean,let ready=ready,text(dir.appendingPathComponent("apply"))?.trimmingCharacters(in:.whitespacesAndNewlines)==version {
                        try install(ready,current)
                    }
                    return
                }
                if ready==nil,exists(retry) {
                    // Replace the previous failure before acknowledging the retry.
                    version=""
                    try publish("checking")
                    try fm.removeItem(at:retry)
                    break
                }
            }
        }
    }
    private func install(_ ready:URL,_ current:String)throws {
        let lock=try acquireGameLock()
        defer{close(lock)}
        func installedTag()->String? {
            text(res.appendingPathComponent("tag"))?.trimmingCharacters(in:.whitespacesAndNewlines)
        }
        guard installedTag()==current else{throw Failure("Installed app changed during play")}
        if let release=Release(ready),release.tag=="rust-"+version,release.newer(current),release.verified(ready) {
            _ = try? run("/bin/sh",[res.appendingPathComponent("install.sh").path,"local",app.path,
                                   ready.appendingPathComponent("rust.txt").path,ready.appendingPathComponent("app.zip").path])
        }
        // The script exchanges whole app directories. Only restart a known
        // version, and never retry an install without another explicit click.
        switch installedTag() {
        case "rust-"+version: try? fm.removeItem(at:ready)
        case current: setenv("MCR_UPDATE_FAILED","1",1)
        default: throw Failure("Unexpected installed Minecraft version")
        }
        try? fm.removeItem(at:dir)
        unsetenv("MCR_UPDATE_DIR")
        try handoff("Minecraft",[])
    }
}

func backgroundUpdates() {
    let id=UUID(),session=UpdateSession(id)
    do {
        try fm.createDirectory(at:session.dir,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        try session.publish("checking")
        let worker=Process()
        worker.executableURL=bin.appendingPathComponent("Minecraft")
        worker.arguments=["--updates",String(getpid()),id.uuidString]
        try worker.run()
        setenv("MCR_UPDATE_DIR",session.dir.path,1)
    } catch {
        try? fm.removeItem(at:session.dir)
        fputs("Minecraft update: \(error)\n",stderr)
    }
}
