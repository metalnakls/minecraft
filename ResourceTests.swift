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
        let unsafe = GameResources.Index.Object(hash:"../unexpected",size:3)
        precondition((try? GameResources.objects(.init(objects:["path":unsafe]))) == nil)
        print("Resource URL, hash, size and deduplication checks passed")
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
