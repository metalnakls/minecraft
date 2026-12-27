import Foundation

@main struct ResourceTests {
    static func main() throws {
        typealias File = GameResources.File
        let sha = "a9993e364706816aba3e25717850c26c9cd0d89d"
        let host = "resources.download.minecraft.net"
        let file = File(sha1:sha,size:3,url:"https://\(host)/a9/\(sha)")
        _ = try file.validated(host:host)
        precondition(file.matches(Data("abc".utf8)))
        precondition(!file.matches(Data("xyz".utf8)))
        precondition(!File(sha1:sha,size:2,url:file.url).matches(Data("abc".utf8)))
        for url in ["https://example.com/a9/\(sha)", "http://\(host)/a9/\(sha)",
                    "https://\(host)/a9/other", "https://\(host):444/a9/\(sha)"] {
            precondition((try? File(sha1:sha,size:3,url:url).validated(host:host)) == nil)
        }
        let item = GameResources.Index.Object(hash:sha,size:3)
        let plan = try GameResources.objects(.init(objects:["sound":item,"duplicate":item]))
        precondition(plan.count == 1 && plan[0].url == file.url)
        let icon = GameResources.Index.Object(hash:String(repeating:"0",count:40),size:1)
        let migration = try GameResources.objects(.init(objects:[
            "icons/icon_128x128.png":icon, "realms/lang/en_us.json":icon,
            "minecraft/lang/en_us.json":item, "icons/shared.png":item]))
        precondition(migration.count == 1 && migration[0].sha1 == sha)
        let unsafe = GameResources.Index.Object(hash:"../unexpected",size:3)
        precondition((try? GameResources.objects(.init(objects:["path":unsafe]))) == nil)
        print("Resource URL, hash, size and deduplication checks passed")
        if CommandLine.arguments.count == 2 {
            // Run inside the excluded test root with a synthetic upgrade.
            let base = URL(fileURLWithPath:CommandLine.arguments[1]).appendingPathComponent(UUID().uuidString)
            try mkdir(base)
            defer { try? fm.removeItem(at:base) }
            let bundle = base.appendingPathComponent("import")
            let legacy = base.appendingPathComponent("resources/horizon-resources.json")
            let old = Data(#"{"minecraft":"26.3"}"#.utf8)
            try put(old, legacy)
            let pinned = #"{"minecraft":{"version":"26.4.1","manifest_sha1":"","client_sha1":""}}"#
            try put(Data(pinned.utf8),bundle.appendingPathComponent("research-lock.json"))
            try put(Data(#"{"output_version":5}"#.utf8),bundle.appendingPathComponent("horizon-prepare.json"))
            let location = try AssetLocation(bundle:bundle,root:base)
            precondition(location.directory.lastPathComponent == "26.4.1.5")
            precondition(!AssetLocation.valid("../26.4.1") && !AssetLocation.valid("26.4.1\n"))
            func check() throws -> URL {
                try prepareResources(tool:URL(fileURLWithPath:"/usr/bin/true"),bundle:bundle,
                                     root:base,installed:nil,interactive:false,online:false,excludeCache:mkdir)
            }
            do { _ = try check(); preconditionFailure("accepted a stale profile") }
            catch let error as AssetError { precondition(error.localizedDescription == "assets version is wrong") }
            try mkdir(location.directory)
            do { _ = try check(); preconditionFailure("accepted an incomplete cache") }
            catch let error as AssetError { precondition(error.localizedDescription == "wrong assets") }
            try put(Data(#"{"minecraft":"26.4.1"}"#.utf8),location.directory.appendingPathComponent("horizon-resources.json"))
            let selected = try check()
            let kept = try Data(contentsOf:legacy)
            precondition(selected.path == location.directory.path && kept == old)
            print("Version mismatch, invalid cache, offline reuse and preservation passed")
            return
        }
        guard CommandLine.arguments.count == 5 else { return }
        // Opt-in check in an excluded build cache. No Java installation or UI.
        let urls = CommandLine.arguments.dropFirst().map { URL(fileURLWithPath:$0) }
        let installed = CommandLine.arguments.last == "-" ? nil : urls[3]
        func launch(online: Bool) throws {
            try prepareResources(tool:urls[0],bundle:urls[1],root:urls[2],installed:installed,
                                 interactive:false,online:online,excludeCache: { path in
                try mkdir(path)
                var local = path
                var values = URLResourceValues()
                values.isExcludedFromBackup = true
                try local.setResourceValues(values)
            })
        }
        try launch(online:true)
        try launch(online:false)
        print("Assembly and offline reuse passed")
    }
}
