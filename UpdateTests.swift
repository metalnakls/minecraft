import Foundation
import Darwin

// swiftc Profile.swift Updates.swift UpdateTests.swift -o "$scratch/check-updates"
// Run from the launcher repo with the scratch directory as the sole argument.
let root=CommandLine.arguments.count==3 ? URL(fileURLWithPath:CommandLine.arguments[1]) :
    URL(fileURLWithPath:CommandLine.arguments[1]).appendingPathComponent(UUID().uuidString)
let app=root.appendingPathComponent("Minecraft.app")
let res=app.appendingPathComponent("Contents/Resources")
let bin=app.appendingPathComponent("Contents/MacOS")
func run(_ path:String,_ args:[String])throws->Int32 {fatalError("Unexpected install")}
func assets(for candidate:URL,interactive:Bool)throws->URL {
    precondition(candidate==app && !interactive)
    let files = candidate.appendingPathComponent("Contents/Resources/import")
    guard exists(files) else { throw Failure("missing test assets") }
    return files
}
func handoff(_ file:String,_ args:[String])throws->Never {fatalError("Unexpected relaunch")}

@main struct UpdateTests {
    static func main()throws {
        if CommandLine.arguments.count==3,CommandLine.arguments[2]=="--progress" {
            let file=root.appendingPathComponent("update-"+UUID().uuidString+".part")
            precondition(UpdateSession.downloadedBytes(file)==nil)
            try Data().write(to:file,options:.withoutOverwriting)
            defer {try? fm.removeItem(at:file)}
            let writer=try FileHandle(forWritingTo:file)
            defer {try? writer.close()}
            precondition(UpdateSession.downloadedBytes(file)==0)
            for n in 1...8 {
                try writer.write(contentsOf:Data(repeating:1,count:65536))
                precondition(UpdateSession.downloadedBytes(file)==n*65536)
            }
            try writer.truncate(atOffset:0)
            precondition(UpdateSession.downloadedBytes(file)==0)
            print("Growing download and retry reset passed")
            return
        }
        if CommandLine.arguments.count==3,CommandLine.arguments[2]=="--hold-lock" {
            let lock=try acquireGameLock()
            try retainGameLock(lock)
            let args=["sh","-c","echo locked; read ack"];let argv=args.map{strdup($0)}+[nil]
            execv("/bin/sh",argv)
            exit(1)
        }
        if CommandLine.arguments.count==3,CommandLine.arguments[2]=="--observe" {
            let monitor=try GameExit(getppid())
            print("observing")
            fflush(stdout)
            guard let clean=try monitor.poll(milliseconds:5000) else{exit(2)}
            print(clean ? "clean":"unclean")
            return
        }
        try mkdir(root)
        defer {try? fm.removeItem(at:root)}
        let feed=URL(fileURLWithPath:"docs")
        guard let signed=Release(feed) else{throw Failure("Invalid signed test feed")}
        precondition(signed.newer("rust-0.1") && !signed.newer(signed.tag))
        try put(Data("rust-5.0 ".utf8),root.appendingPathComponent("rust.txt"))
        try fm.copyItem(at:feed.appendingPathComponent("rust.sig"),to:root.appendingPathComponent("rust.sig"))
        precondition(Release(root)==nil)
        try put(Data("incomplete".utf8),root.appendingPathComponent("app.zip"))
        precondition(!signed.verified(root))

        let rows=Data(#"""
        [
          {"tag_name":"rust-8.0","draft":true,"prerelease":false,"assets":[]},
          {"tag_name":"rust-9.0","draft":false,"prerelease":true,"assets":[]},
          {"tag_name":"v12","draft":false,"prerelease":false,"assets":[]},
          {"tag_name":"rust-7.0.1","draft":false,"prerelease":false,"assets":[]},
          {"tag_name":"rust-3.9","draft":false,"prerelease":false,"assets":[]},
          {"tag_name":"rust-3.10","draft":false,"prerelease":false,"assets":[{"name":"rust.txt","size":73},{"name":"rust.sig","size":89}]}
        ]
        """#.utf8)
        let latest=try GitHubRelease.latest(rows)
        let url=try latest.manifestBase()
        precondition(latest.tag_name=="rust-3.10" && url.hasSuffix("/rust-3.10/"))
        let old=GitHubRelease(tag_name:"rust-3.0",prerelease:false,draft:false,assets:[])
        let legacy=try old.manifestBase()
        precondition(legacy=="https://metalnakls.github.io/minecraft/")
        let partial=GitHubRelease(tag_name:"rust-4.0",prerelease:false,draft:false,assets:[latest.assets[0]])
        precondition((try? partial.manifestBase())==nil)

        let session=UpdateSession(UUID())
        try session.publish("downloading",0.75)
        let state=try JSONDecoder().decode(UpdateState.self,from:Data(contentsOf:session.dir.appendingPathComponent("state.json")))
        precondition(state.progress==0.75 && state.phase=="downloading")

        let info=["CFBundleIdentifier":"tsmc.mcr","CFBundleShortVersionString":"4.0"]
        try put(PropertyListSerialization.data(fromPropertyList:info,format:.xml,options:0),app.appendingPathComponent("Contents/Info.plist"))
        for file in ["Minecraft","game-launch","horizon-client"] {
            let path=bin.appendingPathComponent(file)
            try put(Data(),path)
            try fm.setAttributes([.posixPermissions:0o700],ofItemAtPath:path.path)
        }
        try put(Data("wasm".utf8),bin.appendingPathComponent("horizon-wasm-std.wasm"))
        let library=res.appendingPathComponent("defaults/native/sample.dylib")
        try put(Data("test".utf8),library)
        try put(Data("rust-4.0\n".utf8),res.appendingPathComponent("tag"))
        try put(Data("revision".utf8),res.appendingPathComponent("profile-revision"))
        try put(Data("guiScale:0".utf8),res.appendingPathComponent("defaults/options.txt"))
        let receipt=#"{"mods":["sample"],"libraries":[{"file":"sample.dylib","mod":"sample","sha256":"9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08"}]}"#
        try put(Data(receipt.utf8),res.appendingPathComponent("native-mods.json"))
        precondition((try? verifyPayload(app,"rust-4.0"))==nil)
        try put(Data("mod".utf8),res.appendingPathComponent("defaults/native/horizon-native-mods/sample/horizon-mod.toml"))
        try verifyPayload(app,"rust-4.0")
        // A valid app alone must never reach ready when asset setup failed.
        precondition((try? session.prepareCandidate(app,"rust-4.0")) == nil)
        try mkdir(res.appendingPathComponent("import"))
        try session.prepareCandidate(app,"rust-4.0")
        try put(Data("modified".utf8),library)
        precondition((try? verifyPayload(app,"rust-4.0"))==nil)

        let holder=Process(),signal=Pipe(),ack=Pipe()
        holder.executableURL=URL(fileURLWithPath:CommandLine.arguments[0])
        holder.arguments=[root.path,"--hold-lock"]
        holder.standardOutput=signal
        holder.standardInput=ack
        try holder.run()
        precondition(signal.fileHandleForReading.availableData==Data("locked\n".utf8))
        precondition((try? acquireGameLock())==nil)
        ack.fileHandleForWriting.write(Data("go\n".utf8))
        holder.waitUntilExit()
        close(try acquireGameLock())

        // Observe an execing parent (the same relationship as the real worker).
        for result in ["exit 0","exit 1","kill -TERM $$"] {
            let process=Process()
            process.executableURL=URL(fileURLWithPath:"/bin/sh")
            let output=Pipe(),input=Pipe()
            process.standardOutput=output
            process.standardInput=input
            process.arguments=["-c",#""$1" "$2" --observe & read ack; exec /bin/sh -c "$3""#,
                               "fixture",CommandLine.arguments[0],root.path,result]
            try process.run()
            let started=output.fileHandleForReading.availableData
            precondition(String(decoding:started,as:UTF8.self)=="observing\n")
            input.fileHandleForWriting.write(Data("go\n".utf8))
            process.waitUntilExit()
            let reply=output.fileHandleForReading.readDataToEndOfFile()
            let expected=result=="exit 0" ? "clean\n":"unclean\n"
            precondition(String(decoding:reply,as:UTF8.self)==expected,"Bad exit status for "+result)
        }
        print("Signed feed, versions, progress, payload and clean exit checks passed")
    }
}
