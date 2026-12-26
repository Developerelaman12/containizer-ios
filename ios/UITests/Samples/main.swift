import Foundation

// Fills the folder of the app with things that only look like Windows games, see ../run.sh.
let documents = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let games = documents.appendingPathComponent("Games", isDirectory: true)
let icon = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2]))

func put(_ path: String, _ data: Data = program()) throws {
    let file = games.appendingPathComponent(path)
    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try data.write(to: file)
}

try put("Paper Comet/Paper Comet.exe", program(imports: ["d3d11.dll"], icon: icon))
try put("Paper Comet/UnityPlayer.dll")
try put("Rocket Yard/RocketYard/Binaries/Win64/RocketYard-Win64-Shipping.exe", program(imports: ["d3d12.dll"]))
try put("Старый маяк/lighthouse.exe", program(machine: PeFile.i386, imports: ["d3d9.dll"], tail: Array("PAMU".utf8) + [0, 0, 0, 0]))
try put("Старый маяк/settings.exe")
try put("Тихая станция/station.exe", program(imports: ["d3d11.dll"]))
try put("Тихая станция/EasyAntiCheat/readme.txt", Data())

// This one comes as an archive from another app.
var archive = ZipBuilder()
archive.add("Полярная ночь/polar.exe", program(imports: ["d3d11.dll"], icon: icon), packed: true)
archive.add("Полярная ночь/data/world.pak", Data(count: 60_000_000), packed: true)
let inbox = documents.appendingPathComponent("Inbox", isDirectory: true)
try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
try archive.done().write(to: inbox.appendingPathComponent("polar.zip"))
