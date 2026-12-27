import AppKit
import CryptoKit

// Only the destination app's preparer can accept a directory. The manifest
// version here is used to select a cache and explain a failed upgrade.
struct AssetError: LocalizedError {
    let found: String?
    let expected: String?
    var mismatch: Bool { found != nil && expected != nil && found != expected }
    var errorDescription: String? { mismatch ? "assets version is wrong" : "wrong assets" }
    var recoverySuggestion: String? {
        if let found, let expected, found != expected {
            return "\(found) → \(expected)\nconnect to the internet and open minecraft again"
        }
        return "open minecraft again to resume setup"
    }
}

struct AssetLocation {
    let version: String
    let legacy, directory, cache: URL

    init(bundle: URL, root: URL) throws {
        let lock = try JSONDecoder().decode(GameResources.Lock.Root.self, from:
            Data(contentsOf: bundle.appendingPathComponent("research-lock.json"))).minecraft
        guard Self.valid(lock.version) else { throw AssetError(found:nil, expected:nil) }
        version = lock.version
        legacy = root.appendingPathComponent("resources")
        struct Layout: Decodable { let output_version: UInt32 }
        let stamp = try JSONDecoder().decode(Layout.self, from:
            Data(contentsOf: bundle.appendingPathComponent("horizon-prepare.json")))
        directory = root.appendingPathComponent("cache/game-assets/\(version).\(stamp.output_version)")
        cache = root.appendingPathComponent("cache/first-launch")
    }

    static func valid(_ version: String) -> Bool {
        version.utf8.count <= 48 && version.range(of:#"^[0-9]+(\.[0-9]+)+\z"#,options:.regularExpression) != nil
    }

    static func recorded(_ directory: URL) -> String? {
        struct Stamp: Decodable { let minecraft: String }
        let path = directory.appendingPathComponent("horizon-resources.json")
        guard let data = try? Data(contentsOf: path),
              let stamp = try? JSONDecoder().decode(Stamp.self, from: data),
              valid(stamp.minecraft) else { return nil }
        return stamp.minecraft
    }

    var current: URL { exists(directory) ? directory : legacy }
}

// The signed app pins the version document. It pins the client and index.
// Only the index supplies object hashes. All writes use hash-based paths.
struct GameResources {
    struct Lock: Decodable {
        let version, manifest_sha1, client_sha1: String
        struct Root: Decodable { let minecraft: Lock }
    }
    struct Manifest: Decodable {
        struct Downloads: Decodable { let client: File }
        let id: String
        let downloads: Downloads
        let assetIndex: File
    }
    struct Index: Decodable {
        struct Object: Decodable { let hash: String; let size: Int }
        let objects: [String:Object]
    }
    struct File: Decodable {
        let sha1: String
        let size: Int?
        let url: String

        func validated(host: String) throws -> URL {
            guard sha1.utf8.count == 40, sha1.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }),
                  size.map({ (1...134_217_728).contains($0) }) ?? true,
                  let remote = URL(string: url), remote.scheme == "https",
                  remote.host == host, remote.port == nil, remote.user == nil,
                  remote.password == nil, remote.pathComponents.contains(sha1) ||
                    remote.lastPathComponent == sha1 else {
                throw Failure("Invalid Minecraft resource reference.")
            }
            return remote
        }
        func matches(_ data: Data) -> Bool {
            guard size.map({ $0 == data.count }) ?? (data.count <= 4_194_304) else { return false }
            return Insecure.SHA1.hash(data:data).map { String(format:"%02x",$0) }.joined() == sha1
        }
    }

    private final class Direct: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask,
                        willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest,
                        completionHandler: @escaping (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }

    let tool, bundle, cache, output: URL
    let installed: URL?
    let online: Bool
    let report: @Sendable (String) -> Void

    // Installed files are read-only candidates. The signed index still has
    // to match every byte before the preparer sees a reused object.
    var previous: [URL] {
        let versions = output.deletingLastPathComponent()
        let legacy = versions.deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("resources")
        let other = (try? fm.contentsOfDirectory(at:versions,includingPropertiesForKeys:nil)) ?? []
        return (other.filter { AssetLocation.valid($0.lastPathComponent) } + [legacy]).filter {
            (try? fm.destinationOfSymbolicLink(atPath:$0.path)) == nil && exists($0)
        }
    }

    func run(_ arguments: [String]) throws -> Bool {
        let task = Process()
        task.executableURL = tool
        task.arguments = arguments
        try task.run()
        task.waitUntilExit()
        return task.terminationStatus == 0
    }

    func ready(_ path: URL) throws -> Bool {
        guard exists(path.appendingPathComponent("horizon-resources.json")) else { return false }
        return try run(["--check","--root",bundle.path,"--output",path.path])
    }

    func obtain(_ file: File, host: String, at destination: URL, reuse: [URL],
                session: URLSession) async throws {
        let url = try file.validated(host: host)
        try Task.checkCancellation()
        for candidate in [destination] + reuse {
            if let bytes = try? Data(contentsOf: candidate, options: .mappedIfSafe), file.matches(bytes) {
                if candidate != destination { try put(bytes,destination) }
                return
            }
        }
        guard online else { throw Failure("Connect to the internet to finish the first download.") }
        for attempt in 0...2 {
            do {
                let (local, response) = try await session.download(from: url)
                defer { try? fm.removeItem(at: local) }
                let bytes = try Data(contentsOf:local, options:.mappedIfSafe)
                guard (response as? HTTPURLResponse)?.statusCode == 200, file.matches(bytes) else {
                    throw Failure("Couldn’t verify a downloaded Minecraft file.")
                }
                try put(bytes,destination)
                return
            } catch {
                guard attempt < 2 else { throw error }
                try await Task.sleep(nanoseconds: UInt64(attempt+1) * 1_000_000_000)
            }
        }
    }

    // Horizon imports game assets. Launcher icons and Realms translations never
    // reach the prepared directory and would force a download on every migration.
    static func required(_ name: String) -> Bool {
        !name.hasPrefix("icons/") && !name.hasPrefix("realms/lang/")
    }

    static func objects(_ index: Index) throws -> [File] {
        var unique = [String:File]()
        for (name, object) in index.objects {
            let hash = object.hash
            let url = "https://resources.download.minecraft.net/\(hash.prefix(2))/\(hash)"
            let file = File(sha1: hash, size: object.size, url: url)
            _ = try file.validated(host:"resources.download.minecraft.net")
            if required(name) { unique[hash] = file }
        }
        guard !unique.isEmpty else { throw Failure("Empty Minecraft asset index.") }
        return unique.values.sorted { $0.sha1 < $1.sha1 }
    }

    func prepare() async throws {
        let lockURL = bundle.appendingPathComponent("research-lock.json")
        let lock = try JSONDecoder().decode(Lock.Root.self,from:Data(contentsOf:lockURL)).minecraft
        let version = lock.version
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 600
        let session = URLSession(configuration: configuration, delegate: Direct(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let manifest = cache.appendingPathComponent("version.json")
        let jar = cache.appendingPathComponent("client.jar")
        let assets = cache.appendingPathComponent("assets")
        let index = cache.appendingPathComponent("asset-index.json")
        let facts = bundle.appendingPathComponent("facts.zip")
        let meta = "piston-meta.mojang.com"
        report("Checking Minecraft \(version) files…")
        guard exists(facts), version.range(of:#"^[0-9]+(\.[0-9]+)+$"#,options:.regularExpression) != nil
        else { throw Failure("The app is missing its game data tables.") }
        let source = File(sha1:lock.manifest_sha1,size:nil,
                          url:"https://\(meta)/v1/packages/\(lock.manifest_sha1)/\(version).json")
        try await obtain(source,host:meta,at:manifest,
                         reuse:installed.map { [$0.appendingPathComponent("versions/\(version)/\(version).json")] } ?? [],
                         session:session)
        let game = try JSONDecoder().decode(Manifest.self,from:Data(contentsOf:manifest))
        guard game.id == version, game.downloads.client.sha1 == lock.client_sha1,
              game.assetIndex.size != nil, game.downloads.client.size != nil
        else { throw Failure("This Minecraft version does not match the app.") }
        report("Getting the Minecraft \(version) client…")
        let jars = installed.map { root in
            [version,"Fabric \(version)"].map { root.appendingPathComponent("versions/\($0)/\($0).jar") }
        } ?? []
        try await obtain(game.downloads.client,host:"piston-data.mojang.com",at:jar,reuse:jars,session:session)
        try await obtain(game.assetIndex,host:meta,at:index,reuse:[],session:session)
        let inventory = try JSONDecoder().decode(Index.self,from:Data(contentsOf:index))
        let files = try Self.objects(inventory)
        var names = [String:String]()
        for (name,item) in inventory.objects {
            let parts = name.components(separatedBy:"/")
            guard !parts.contains(""), !parts.contains("."), !parts.contains(".."),
                  !name.contains("\\"), !name.contains("\0") else {
                throw Failure("Invalid Minecraft resource reference.")
            }
            if Self.required(name) { names[item.hash] = "assets/" + name }
        }
        let sources = previous
        try await withThrowingTaskGroup(of:Void.self) { group in
            report("Checking and downloading files · 0 of \(files.count)")
            for (i,file) in files.enumerated() {
                if group.isCancelled { throw CancellationError() }
                if i >= 8 {
                    try await group.next()
                    let done = i - 7
                    if done % 20 == 0 { report("Checking and downloading files · \(done) of \(files.count)") }
                }
                let relative = names[file.sha1]
                group.addTask {
                    let key = "objects/\(file.sha1.prefix(2))/\(file.sha1)"
                    var previous = installed.map { [$0.appendingPathComponent("assets/"+key)] } ?? []
                    if let relative {
                        for source in sources where !linked(source,relative) {
                            previous.append(source.appendingPathComponent(relative))
                        }
                    }
                    try await obtain(file,host:"resources.download.minecraft.net",at:assets.appendingPathComponent(key),
                                     reuse:previous,session:session)
                }
            }
            try await group.waitForAll()
        }
        try Task.checkCancellation()
        report("Preparing blocks, textures and sounds…")
        // The helper writes its imported manifest below --root for sounds.
        try put(Data(contentsOf:lockURL), cache.appendingPathComponent("research-lock.json"))
        let staged = cache.appendingPathComponent("assembled")
        if exists(staged) { try fm.removeItem(at: staged) }
        let paths = ["--output",staged.path,"--assets-dir",assets.path]
        guard try run(["assemble","--facts",facts.path,"--client-jar",jar.path,"--asset-index",index.path] + paths),
              try run(["sounds","--root",cache.path,"--version-json",manifest.path] + paths),
              try ready(staged) else { throw Failure("Couldn’t prepare the game files.") }
        try Task.checkCancellation()
        try fm.moveItem(at:staged,to:output)
        try? fm.removeItem(at:cache)
    }
}

// The launcher runs synchronously until it hands the process to the game.
// Keep AppKit on the main thread while downloads and assembly run off it.
private final class ResourceProgress: @unchecked Sendable {
    private let lock = NSLock()
    private var message = "Checking Minecraft files…"
    private var result: Result<Void,Error>?

    func update(_ text: String) {
        lock.lock(); defer { lock.unlock() }
        message = text
    }
    func finish(_ value: Result<Void,Error>) {
        lock.lock(); defer { lock.unlock() }
        result = value
    }
    func current() -> (String,Result<Void,Error>?) {
        lock.lock(); defer { lock.unlock() }
        return (message,result)
    }
}

@discardableResult
func prepareResources(tool: URL, bundle: URL, root: URL, installed: URL?,
                      interactive: Bool, online: Bool, excludeCache: (URL)throws->Void) throws -> URL {
    var failure = AssetError(found:nil,expected:nil)
    do {
        let location = try AssetLocation(bundle:bundle,root:root)
        guard !linked(root,"cache/game-assets/\(location.directory.lastPathComponent)/horizon-resources.json"),
              !linked(root,"cache/first-launch") else { throw failure }
        let status = ResourceProgress()
        let job = GameResources(tool:tool, bundle:bundle, cache:location.cache,
                                output:location.directory, installed:installed,
                                online:online, report:{ status.update($0) })
        if try job.ready(location.directory) { return location.directory }
        let legacy = linked(root,"resources/horizon-resources.json") ? nil : AssetLocation.recorded(location.legacy)
        if legacy == location.version, try job.ready(location.legacy) { return location.legacy }

        // Keep the running game and rollback on their current resource set.
        // Never replace an unknown directory, even after a failed verification.
        let found = exists(location.directory) ? AssetLocation.recorded(location.directory) : legacy
        failure = AssetError(found:found,expected:location.version)
        guard !exists(location.directory) else { throw failure }
        let parent = location.directory.deletingLastPathComponent()
        try excludeCache(parent)
        let lock = open(parent.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard lock >= 0 else { throw failure }
        defer { close(lock) }
        guard flock(lock, LOCK_EX | LOCK_NB) == 0 else { throw failure }
        if try job.ready(location.directory) { return location.directory }
        try excludeCache(location.cache)
        try prepareInBackground(job, status, interactive)
        return location.directory
    } catch {
        fputs("Minecraft: \(error.localizedDescription)\n",stderr)
        throw failure
    }
}

private func prepareInBackground(_ job: GameResources, _ status: ResourceProgress, _ interactive: Bool) throws {
    var panel: NSPanel?
    var label: NSTextField?
    if interactive {
        let window = NSPanel(contentRect: NSRect(x:0,y:0,width:420,height:82),
                             styleMask:[.titled], backing:.buffered,defer:false)
        window.title = "Preparing Minecraft"
        let field = NSTextField(labelWithString: "")
        field.frame = NSRect(x:20,y:41,width:380,height:22)
        let bar = NSProgressIndicator(frame:NSRect(x:20,y:18,width:380,height:16))
        bar.isIndeterminate = true
        bar.startAnimation(nil)
        window.contentView?.addSubview(field)
        window.contentView?.addSubview(bar)
        window.center()
        window.makeKeyAndOrderFront(nil)
        panel = window
        label = field
    }
    defer { panel?.orderOut(nil) }
    Task.detached {
        do { try await job.prepare(); status.finish(.success(())) }
        catch { status.finish(.failure(error)) }
    }
    while true {
        let (message,result) = status.current()
        if let result {
            try result.get()
            return
        }
        if let label {
            if label.stringValue != message { label.stringValue = message }
            if let event = NSApp.nextEvent(matching:.any,until:Date(timeIntervalSinceNow:0.1),
                                           inMode:.default,dequeue:true) { NSApp.sendEvent(event) }
            NSApp.updateWindows()
        } else {
            Thread.sleep(forTimeInterval:0.1)
        }
    }
}
