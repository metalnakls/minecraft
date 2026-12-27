import Foundation
@main struct Tests {
    static func main()throws {
        let local="mcopt.shade.drsFps=120\nmcopt.shade.user.bloom=33\nmcopt.shade.preset=performance\nmcopt.shade.resolution=0.5\nunknown=keep\n"
        let bundled="mcopt.shade.user.bloom=182\nmcopt.shade.preset=quality\nmcopt.shade.drsFps=60\n"
        let reset=replacingStyle(local,with:bundled)
        precondition(reset=="mcopt.shade.drsFps=120\nmcopt.shade.preset=performance\nmcopt.shade.resolution=0.5\nunknown=keep\nmcopt.shade.user.bloom=182\n")
        precondition(replacingStyle(reset,with:bundled)==reset)
        precondition(pairs(replacingStyle(reset,with:local),"=")==pairs(local,"="))
        if CommandLine.arguments.dropFirst().first=="--style-only" {print("Shader style checks passed");return}
        let base=URL(fileURLWithPath:CommandLine.arguments[1])
        let release=base.appendingPathComponent("defaults"),player=base.appendingPathComponent("player")
        func save(_ dir:URL,_ path:String,_ s:String)throws{try put(Data(s.utf8),dir.appendingPathComponent(path))}
        let original="guiScale:0\nscroll:1\nfov:0.35\nkey_key.togglePerspective:key.keyboard.backslash\nresourcePacks:[\"local\"]\n"
        try save(release,"options.txt",original)
        let controller="bindLayout:2\nbind_key.use:rb\n"
        try save(release,"horizon-controller.txt",controller)
        try save(release,"horizon-graphics.txt","resolutionScale:75\n")
        try save(release,"config/view.json","{}")
        try save(release,"horizon-mods.txt","mod.flesh_to_leather:false\n")
        try save(release,"horizon-mods/a.hmod","A")
        try save(release,"resourcepacks/b.zip","B")
        try syncProfile(release,player,"one")
        precondition(text(player.appendingPathComponent("options.txt")) != nil)
        // The player matched an older release. Its next version drops two keys
        // and ships the other two as if the player had never launched.
        let progress="tutorialStep:none\nskipMultiplayerWarning:true\njoinedFirstServer:true\nonboardAccessibility:false\n"
        let legacy=player.appendingPathComponent(".mcr-release.json")
        var previous=try JSONDecoder().decode(Receipt.self,from:Data(contentsOf:legacy))
        previous.settings["options.txt"]!.merge(pairs(progress,":")) { _,value in value }
        try put(JSONEncoder().encode(previous),legacy)
        let configured="# keep this\n"+original.replacingOccurrences(of:"guiScale:0",with:"guiScale:3")+progress
        try save(player,"options.txt",configured)
        try save(player,"horizon-controller.txt",controller)
        try save(release,"horizon-controller.txt","bindLayout:2\nbind_key.use:left\n")
        try save(release,"horizon-graphics.txt","resolutionScale:50\n")
        try save(release,"config/view.json","{\"enabled\":true}")
        try save(player,"resourcepacks/b.zip","personal")
        try save(release,"options.txt","guiScale:1\nscroll:2\nfov:0.0\nkey_key.togglePerspective:key.keyboard.f5\nresourcePacks:[]\ntutorialStep:movement\nskipMultiplayerWarning:false\n")
        try save(release,"resourcepacks/b.zip","C")
        try fm.removeItem(at:release.appendingPathComponent("horizon-mods/a.hmod"))
        try save(release,"native/horizon-native-mods/spatial_gui/horizon-mod.toml","installed")
        try save(player,"horizon-mods.txt","mod.flesh_to_leather:false\n")
        try save(release,"horizon-mods.txt","mod.flesh_to_leather:true\nmod.spatial_gui:true\n")
        try syncProfile(release,player,"two")
        precondition(text(player.appendingPathComponent("native/horizon-native-mods/spatial_gui/horizon-mod.toml"))=="installed")
        precondition(pairs(text(player.appendingPathComponent("horizon-mods.txt"))!,":")==["mod.flesh_to_leather":"false","mod.spatial_gui":"true"])
        precondition(text(player.appendingPathComponent("options.txt"))==configured)
        precondition(text(player.appendingPathComponent("horizon-controller.txt"))==controller)
        precondition(text(player.appendingPathComponent("horizon-graphics.txt"))=="resolutionScale:75\n")
        precondition(text(player.appendingPathComponent("config/view.json"))=="{}")
        try fm.removeItem(at:release.appendingPathComponent("horizon-controller.txt"))
        try fm.removeItem(at:release.appendingPathComponent("options.txt"))
        try syncProfile(release,player,"assets")
        precondition(text(player.appendingPathComponent("horizon-controller.txt"))==controller)
        precondition(text(player.appendingPathComponent("options.txt"))==configured)
        precondition(text(player.appendingPathComponent("resourcepacks/b.zip"))=="personal")
        precondition(!exists(player.appendingPathComponent("horizon-mods/a.hmod")))
        let java=base.appendingPathComponent("java")
        try save(java,"home/Fabric 26.3/saves/JJ/level.dat","world")
        try linkWorlds(player,java)
        precondition(text(player.appendingPathComponent("saves/JJ/level.dat"))=="world")
        let lib="native/a.dylib", untracked="native/b.dylib", map="horizon-mods/world_atlas.hmod"
        let receipt=player.appendingPathComponent(".mcr-release.json")
        try save(release,lib,"previous")
        try syncProfile(release,player,"three")
        var old=try JSONDecoder().decode(Receipt.self,from:Data(contentsOf:receipt))
        old.overrides.insert(lib)
        try put(JSONEncoder().encode(old),receipt)
        try save(player,untracked,"3.0")
        try save(player,map,"handmade")
        let migration=[untracked:digest(Data("3.0".utf8)), map:digest(Data("shipped".utf8))]
        try put(JSONEncoder().encode(migration),base.appendingPathComponent("profile-legacy.json"))
        for path in [lib,untracked,map] {try save(release,path,"next")}
        try syncProfile(release,player,"four",checkOnly:true)
        precondition(text(player.appendingPathComponent(lib))=="previous")
        try syncProfile(release,player,"four")
        precondition(text(player.appendingPathComponent(lib))=="next")
        precondition(text(player.appendingPathComponent(untracked))=="next")
        precondition(text(player.appendingPathComponent(map))=="handmade")
        try save(player,untracked,"local")
        try save(release,lib,"pending")
        try save(release,untracked,"changed")
        precondition((try? syncProfile(release,player,"five")) == nil)
        precondition(text(player.appendingPathComponent(lib))=="next")
        precondition(text(player.appendingPathComponent(untracked))=="local")
        let after=try JSONDecoder().decode(Receipt.self,from:Data(contentsOf:receipt))
        precondition(after.tag=="four" && !after.overrides.contains(lib))
        try fm.removeItem(at:player.appendingPathComponent(untracked))
        try syncProfile(release,player,"five")
        precondition(!exists(player.appendingPathComponent(untracked)))
        precondition(text(player.appendingPathComponent(lib))=="pending")
        print("defaults, linked saves, overrides, partial installs, preflight and local removals passed")
    }
}
