import AppKit
import CryptoKit

// The signed app pins Mojang's version document. The document pins the client and
// index. Only the index supplies object hashes. No manifest-controlled file paths.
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

    static func objects(_ index: Index) throws -> [File] {
        var unique = [String:File]()
        for object in index.objects.values {
            let hash = object.hash
            let url = "https://resources.download.minecraft.net/\(hash.prefix(2))/\(hash)"
            let file = File(sha1: hash, size: object.size, url: url)
            _ = try file.validated(host:"resources.download.minecraft.net")
            unique[hash] = file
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
        let files = try Self.objects(JSONDecoder().decode(Index.self,from:Data(contentsOf:index)))
        try await withThrowingTaskGroup(of:Void.self) { group in
            report("Checking and downloading files · 0 of \(files.count)")
            for (i,file) in files.enumerated() {
                if group.isCancelled { throw CancellationError() }
                if i >= 8 {
                    try await group.next()
                    let done = i - 7
                    if done % 20 == 0 { report("Checking and downloading files · \(done) of \(files.count)") }
                }
                group.addTask {
                    let key = "objects/\(file.sha1.prefix(2))/\(file.sha1)"
                    let previous = installed.map { [$0.appendingPathComponent("assets/"+key)] } ?? []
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

func prepareResources(tool: URL, bundle: URL, root: URL, installed: URL?,
                      interactive: Bool, online: Bool, excludeCache: (URL)throws->Void) throws {
    let output = root.appendingPathComponent("resources")
    let cache = root.appendingPathComponent("cache/first-launch")
    let status = ResourceProgress()
    let job = GameResources(tool: tool, bundle: bundle, cache: cache, output: output,
                            installed: installed, online: online, report: { status.update($0) })
    if try job.ready(output) { return }
    guard !exists(output) else { throw Failure("Existing game resources need repair. No files were replaced.") }
    guard (try? fm.destinationOfSymbolicLink(atPath:cache.path)) == nil else {
        throw Failure("Unexpected link in the resource cache.")
    }
    try excludeCache(cache)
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
            do { try result.get(); return }
            catch {
                throw Failure("\(error.localizedDescription) Open Minecraft again to resume setup.")
            }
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
