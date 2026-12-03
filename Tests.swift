import Foundation
@main struct Tests {
    static func main()throws {
        let base=URL(fileURLWithPath:CommandLine.arguments[1])
        let release=base.appendingPathComponent("defaults"),player=base.appendingPathComponent("player")
        func save(_ dir:URL,_ path:String,_ s:String)throws{try put(Data(s.utf8),dir.appendingPathComponent(path))}
        try save(release,"options.txt","guiScale:0\nscroll:1\n")
        try save(release,"horizon-mods/a.hmod","A")
        try save(release,"resourcepacks/b.zip","B")
        try syncProfile(release,player,"one")
        precondition(text(player.appendingPathComponent("options.txt")) != nil)
        try save(player,"options.txt","guiScale:3\nscroll:1\n")
        try save(player,"resourcepacks/b.zip","personal")
        try save(release,"options.txt","guiScale:1\nscroll:2\n")
        try save(release,"resourcepacks/b.zip","C")
        try fm.removeItem(at:release.appendingPathComponent("horizon-mods/a.hmod"))
        try save(release,"native/horizon-native-mods/spatial_gui/horizon-mod.toml","installed")
        try save(player,"horizon-mods.txt","mod.flesh_to_leather:false\n")
        try save(release,"horizon-mods.txt","mod.flesh_to_leather:true\nmod.spatial_gui:true\n")
        try syncProfile(release,player,"two")
        precondition(text(player.appendingPathComponent("native/horizon-native-mods/spatial_gui/horizon-mod.toml"))=="installed")
        precondition(pairs(text(player.appendingPathComponent("horizon-mods.txt"))!,":")==["mod.flesh_to_leather":"false","mod.spatial_gui":"true"])
        precondition(text(player.appendingPathComponent("options.txt"))=="guiScale:3\nscroll:2\n")
        precondition(text(player.appendingPathComponent("resourcepacks/b.zip"))=="personal")
        precondition(!exists(player.appendingPathComponent("horizon-mods/a.hmod")))
        let java=base.appendingPathComponent("java")
        try save(java,"home/Fabric 26.3/saves/JJ/level.dat","world")
        try linkWorlds(player,java)
        precondition(text(player.appendingPathComponent("saves/JJ/level.dat"))=="world")
        precondition(mergePacks("[\"mine\"]","[\"disabled\"]","[\"disabled\",\"new\"]")=="[\"mine\",\"new\"]")
        print("defaults, overrides, updates, removals and linked saves passed")
    }
}
