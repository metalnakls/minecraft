import AppKit
import ImageIO
import UniformTypeIdentifiers
import CryptoKit
import Darwin

let env=ProcessInfo.processInfo.environment
let bin=Bundle.main.executableURL!.deletingLastPathComponent()
let app=bin.deletingLastPathComponent().deletingLastPathComponent()
let res=app.appendingPathComponent("Contents/Resources")
let support=fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
let root=env["MCR_DATA_DIR"].map{URL(fileURLWithPath:$0)} ?? support.appendingPathComponent("mcr")
let args=Array(CommandLine.arguments.dropFirst()).filter{!$0.hasPrefix("-psn_")}

func run(_ path:String,_ params:[String]) throws -> Int32 {
    let p=Process();p.executableURL=URL(fileURLWithPath:path);p.arguments=params
    try p.run();p.waitUntilExit();return p.terminationStatus
}
func replace(_ target:URL)throws {
    if exists(target) {
        if Bundle(url:target)?.bundleIdentifier=="tsmc.minecraft" {
            let java=target.deletingLastPathComponent().appendingPathComponent("Minecraft J.app")
            guard !exists(java) else{throw Failure("Both Java app names exist. Neither was changed.")}
            try fm.moveItem(at:target,to:java)
            do {try fm.moveItem(at:app,to:target)}
            catch {try fm.moveItem(at:java,to:target);throw error}
            return
        }
        guard Bundle(url:target)?.bundleIdentifier=="tsmc.mcr",
              (try? fm.destinationOfSymbolicLink(atPath:target.path)) == nil else{throw Failure("Unknown app at "+target.path)}
        guard renamex_np(app.path,target.path,UInt32(RENAME_SWAP))==0 else{throw Failure(String(cString:strerror(errno)))}
    } else {try fm.moveItem(at:app,to:target)}
}
func validName(_ n:String)->Bool {n.range(of:"^[A-Za-z0-9_]{1,16}$",options:.regularExpression) != nil}
func player()throws->String {
    let file=root.appendingPathComponent("horizon-player.txt")
    if exists(file) {
        guard let name=pairs(text(file) ?? "",":")["name"],validName(name) else{throw Failure("Check the name in horizon-player.txt.")}
        return name.lowercased()
    }
    guard !args.contains("--check-profile") else{throw Failure("Missing test profile username.")}
    NSApplication.shared.activate(ignoringOtherApps:true)
    let prompt=NSAlert()
    prompt.messageText="What’s your Minecraft username?"
    prompt.informativeText="Use your exact Java username, including capital letters, to keep your offline inventory and position. Use 1–16 letters, numbers or underscores."
    let field=NSTextField(frame:NSRect(x:0,y:0,width:280,height:24))
    prompt.accessoryView=field;prompt.addButton(withTitle:"Play");prompt.addButton(withTitle:"Cancel")
    prompt.window.initialFirstResponder=field
    while prompt.runModal() == .alertFirstButtonReturn {
        let name=field.stringValue.trimmingCharacters(in:.whitespacesAndNewlines)
        if validName(name) {try put(Data(("name:"+name+"\n").utf8),file);return name.lowercased()}
    }
    exit(0)
}
// Invoked only by a click on the Home character. The child owns a native
// panel and sends bytes over its pipe. No file path enters game data.
func pickSkin() throws {
    let application = NSApplication.shared
    application.setActivationPolicy(.accessory)
    let game = NSRunningApplication(processIdentifier: getppid())
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.png]
    panel.canChooseDirectories = false
    panel.allowsMultipleSelection = false
    application.activate(ignoringOtherApps: true)
    defer { game?.activate(options: []) }
    while panel.runModal() == .OK, let url = panel.url {
        do {
            let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey]
            let values = try url.resourceValues(forKeys: keys)
            let limit = 2 * 1024 * 1024
            guard values.isRegularFile == true, let size = values.fileSize, (33...limit).contains(size)
            else { throw CocoaError(.fileReadCorruptFile) }
            let file = try FileHandle(forReadingFrom: url)
            defer { try? file.close() }
            guard let data = try file.read(upToCount: limit+1), data.count == size,
                  data.starts(with: [137,80,78,71,13,10,26,10]),
                  Array(data[16..<20]) == [0,0,0,64],
                  Array(data[20..<24]) == [0,0,0,64] || Array(data[20..<24]) == [0,0,0,32],
                  let src = CGImageSourceCreateWithData(data as CFData, nil),
                  CGImageSourceGetCount(src) == 1,
                  CGImageSourceCreateImageAtIndex(src, 0, nil) != nil
            else { throw CocoaError(.fileReadCorruptFile) }
            try FileHandle.standardOutput.write(contentsOf: data)
            return
        } catch {
            NSAlert(error: error).runModal()
        }
    }
}
func exclude(_ dir:URL)throws {
    try mkdir(dir)
    var local=dir
    var values=URLResourceValues()
    values.isExcludedFromBackup=true
    try local.setResourceValues(values)
    guard getxattr(dir.path,"com.apple.metadata:com_apple_backup_excludeItem",nil,0,0,0)>0 else{
        throw Failure("Could not exclude local cache from backups.")
    }
}
// Prefer the player's already-installed packs. Avoid republishing restricted archives.
func importPacks(_ online:Bool)throws {
    let marker=root.appendingPathComponent(".mcr-imported-packs")
    guard !exists(marker) else{return}
    let packs=root.appendingPathComponent("resourcepacks")
    try mkdir(packs)
    let java=support.appendingPathComponent("minecraft")
    let fresh="FreshAnimations_v1.11.2_26.1+.zip"
    for file in [fresh,"Painted Pixels v6"] where !exists(packs.appendingPathComponent(file)) {
        if env["MCR_DATA_DIR"]==nil {
            for dir in ["home/Fabric 26.3/resourcepacks","resourcepacks"] {
                let old=java.appendingPathComponent(dir).appendingPathComponent(file)
                if exists(old) {try fm.copyItem(at:old,to:packs.appendingPathComponent(file));break}
            }
        }
    }
    if !exists(packs.appendingPathComponent(fresh)) {
        guard online else{return}
        let archive=updates.appendingPathComponent("fresh.zip")
        defer{try? fm.removeItem(at:archive)}
        guard try run("/usr/bin/curl",["-fsS","--max-time","15","--max-filesize","2000000","-o",archive.path,
            "https://cdn.modrinth.com/data/50dA9Sha/versions/xfE3qfr5/FreshAnimations_v1.11.2_26.1%2B.zip"])==0,
            digest(try Data(contentsOf:archive))=="8df24af99d185e49612b16f8f7a5bfc637997728a8e9746d3349b1a44f901e05" else{return}
        try fm.moveItem(at:archive,to:packs.appendingPathComponent(fresh))
    }
    try put(Data(),marker)
}
func handoff(_ file:String,_ arguments:[String]) throws -> Never {
    let path=bin.appendingPathComponent(file).path
    let argv=([path]+arguments).map{strdup($0)}+[nil]
    execv(path,argv)
    throw Failure(String(cString:strerror(errno)))
}
func assets(for candidate: URL, interactive: Bool) throws -> URL {
    let contents = candidate.appendingPathComponent("Contents")
    return try prepareResources(tool:contents.appendingPathComponent("MacOS/horizon-prepare"),
                                bundle:contents.appendingPathComponent("Resources/import"), root:root,
                                installed:env["MCR_DATA_DIR"] == nil ? support.appendingPathComponent("minecraft") : nil,
                                interactive:interactive, online:env["MCR_OFFLINE"] == nil, excludeCache:exclude)
}

func start()throws {
    if args==["--prepare-assets"] {
        _ = try assets(for:app,interactive:false)
        return
    }
    let installing=args.count==2 && args.first=="--install-at"
    if args==["--verify-payload"] || installing {
        guard let tag=text(res.appendingPathComponent("tag"))?.trimmingCharacters(in:.whitespacesAndNewlines),
              Release.valid(tag) else{throw Failure("Invalid release tag")}
        try verifyPayload(app,tag)
        if installing {try replace(URL(fileURLWithPath:args[1]))}
        else {print("Verified",tag)}
        return
    }
    if args.contains("--print-paths"), env["MCR_RESOURCES_DIR"] == nil,
       let location = try? AssetLocation(bundle:res.appendingPathComponent("import"), root:root) {
        setenv("MCR_RESOURCES_DIR",location.current.path,1)
    }
    if args.contains("--print-paths") || args.contains("--launcher"){try handoff("game-launch",args)}
    if args.isEmpty && !NSEvent.modifierFlags.intersection([.command,.option]).isEmpty {
        try handoff("game-launch",["--launcher"])
    }
    try mkdir(root)
    let lock=try acquireGameLock()
    defer{close(lock)}
    if args==["--reset-shader-style"] || args==["--restore-shader-style"] {
        try changeShaderStyle(res.appendingPathComponent("defaults"),root,restore:args[0]=="--restore-shader-style")
        return
    }
    guard let tag=text(res.appendingPathComponent("tag"))?.trimmingCharacters(in:.whitespacesAndNewlines) else{throw Failure("Missing release tag")}
    for sub in ["lod-mesh","player-skins","updates","panoramas"] {
        try exclude(root.appendingPathComponent("cache/"+sub))
    }
    let online=env["MCR_DATA_DIR"]==nil && env["MCR_OFFLINE"]==nil
    let name=try player()
    let prepared = env["MCR_RESOURCES_DIR"] == nil ? try assets(for:app,interactive:args.isEmpty) : nil
    if env["MCR_DATA_DIR"]==nil {try linkWorlds(root,support.appendingPathComponent("minecraft"))}
    try? importPacks(online)
    let revision=text(res.appendingPathComponent("profile-revision")) ?? tag
    try syncProfile(res.appendingPathComponent("defaults"),root,tag+"-"+revision)
    setenv("MCR_NATIVE_DIR",root.appendingPathComponent("native").path,1)
    // MCUI owns the personal history. The previous per-name cache is
    // read once by the picker for this profile, never as a public roster.
    setenv("MCR_SKIN_PROFILE",name,1)
    unsetenv("MCR_SHARED_SKINS")
    if args==["--check-profile"] {print(name,ProcessInfo.processInfo.environment["HORIZON_OFFLINE_SKIN"] ?? "default");return}
    unsetenv("MCR_UPDATE_DIR")
    if online {backgroundUpdates()}
    // Only this client gets the selected path. A new updater must select its own.
    if let prepared {setenv("MCR_RESOURCES_DIR",prepared.path,1)}
    unsetenv("MCR_UPDATE_FAILED")
    try retainGameLock(lock)
    try handoff("game-launch",args)
}
if args==["--pick-skin"] {
    do { try pickSkin() } catch { exit(1) }
    exit(0)
}
if args.first=="--updates" {
    guard args.count==3,let parent=Int32(args[1]),parent>1,parent==getppid(),
          let id=UUID(uuidString:args[2]),
          let current=text(res.appendingPathComponent("tag"))?.trimmingCharacters(in:.whitespacesAndNewlines),
          Release.valid(current) else{exit(1)}
    let session=UpdateSession(id)
    do {
        try session.watch(parent,current)
        try? fm.removeItem(at:session.dir)
    } catch {
        fputs("Minecraft update: \(error)\n",stderr)
        try? session.publish("failed",error:error.localizedDescription)
        exit(1)
    }
    exit(0)
}
if args.count==2 && args[0]=="--verify-feed" {
    guard let release=Release(URL(fileURLWithPath:args[1])) else {exit(1)}
    print(release.tag)
    exit(0)
}
if args.isEmpty {_ = NSApplication.shared}
do {try start()} catch {
    fputs(error.localizedDescription+"\n",stderr)
    if args.isEmpty {
        if let issue = error as? AssetError {
            let alert = NSAlert()
            alert.messageText = issue.localizedDescription
            alert.informativeText = issue.recoverySuggestion ?? ""
            alert.runModal()
        } else {NSAlert(error:error).runModal()}
    }
    exit(1)
}
