import Foundation
import CryptoKit
import Darwin

struct Release {
    let tag:String
    let sha:String
    static let key="CVcLWiitta15Lm4GWP6NjS9D5fH1XKaCPcekfycy1gY="
    init?(_ dir:URL) {
        guard let bytes=try? Data(contentsOf:dir.appendingPathComponent("rust.txt")),
              let encoded=text(dir.appendingPathComponent("rust.sig")),
              let signature=Data(base64Encoded:encoded.trimmingCharacters(in:.whitespacesAndNewlines)),
              let key=try? Curve25519.Signing.PublicKey(rawRepresentation:Data(base64Encoded:Self.key)!),
              key.isValidSignature(signature,for:bytes) else{return nil}
        let value=String(decoding:bytes,as:UTF8.self).trimmingCharacters(in:.whitespacesAndNewlines)
        guard value.range(of:"^rust-[0-9]+([.][0-9]+)+ [a-f0-9]{64}$",options:.regularExpression) != nil else{return nil}
        let fields=value.split(separator:" ")
        tag=String(fields[0]);sha=String(fields[1])
    }
    func newer(_ current:String)->Bool { tag.compare(current,options:.numeric) == .orderedDescending }
    func verified(_ dir:URL)->Bool {
        guard let archive=try? Data(contentsOf:dir.appendingPathComponent("app.zip"),options:.mappedIfSafe) else{return false}
        return digest(archive)==sha
    }
}

let updates=root.appendingPathComponent("cache/updates")
let pending=updates.appendingPathComponent("ready")
func installPending(_ current:String)throws {
    guard let release=Release(pending),release.newer(current),release.verified(pending) else{return}
    let result=try run("/bin/sh",[res.appendingPathComponent("install.sh").path,"local",app.path,
            pending.appendingPathComponent("rust.txt").path,pending.appendingPathComponent("app.zip").path])
    if result==0 {try? fm.removeItem(at:pending)}
}
func due(_ last:Double,_ now:Double)->Double { last > now ? 0 : max(0,86400-(now-last)) }
func checkUpdate(_ current:String)throws {
    let work=updates.appendingPathComponent("download")
    if exists(work){try fm.removeItem(at:work)}
    try mkdir(work)
    defer{try? fm.removeItem(at:work)}
    func get(_ url:String,_ file:String,_ maxBytes:String)throws {
        guard try run("/usr/bin/curl",["--proto","=https","--proto-redir","=https","-fsSL",
            "--max-time","300","--max-filesize",maxBytes,"-o",work.appendingPathComponent(file).path,url])==0
        else{throw Failure("Update download unavailable")}
    }
    for f in ["rust.txt","rust.sig"] {
        try get("https://metalnakls.github.io/minecraft/"+f,f,"512")
    }
    guard let release=Release(work),release.newer(current) else{return}
    if let ready=Release(pending),!release.newer(ready.tag),ready.verified(pending){return}
    try get("https://github.com/metalnakls/minecraft/releases/download/"+release.tag+"/Minecraft-arm64.zip","app.zip","536870912")
    guard release.verified(work) else{throw Failure("Update checksum mismatch")}
    if exists(pending){try fm.removeItem(at:pending)}
    try fm.moveItem(at:work,to:pending)
}
func watchUpdates(_ parent:pid_t)throws {
    guard parent==getppid(),parent>1,let tag=text(res.appendingPathComponent("tag")) else{return}
    try mkdir(updates)
    let lock=open(updates.appendingPathComponent("lock").path,O_CREAT|O_RDWR|O_CLOEXEC,0o600)
    guard lock>=0,flock(lock,LOCK_EX|LOCK_NB)==0 else{return}
    defer{close(lock)}
    let done=DispatchSemaphore(value:0)
    let exitEvent=DispatchSource.makeProcessSource(identifier:parent,eventMask:.exit,queue:.global(qos:.utility))
    exitEvent.setEventHandler{done.signal()}
    exitEvent.resume()
    defer{exitEvent.cancel()}
    let stamp=updates.appendingPathComponent("checked")
    while parent==getppid() {
        let now=Date().timeIntervalSince1970
        let delay=due(Double(text(stamp) ?? "") ?? 0,now)
        if delay>0 {
            if done.wait(wallTimeout:.now()+delay) == .success{return}
            continue
        }
        try put(Data(String(now).utf8),stamp)
        do {try checkUpdate(tag)} catch {fputs("Minecraft update: \(error)\n",stderr)}
    }
}
func backgroundUpdates() {
    let worker=Process()
    worker.executableURL=bin.appendingPathComponent("Minecraft")
    worker.arguments=["--updates",String(getpid())]
    worker.qualityOfService = .utility
    try? worker.run()
}
