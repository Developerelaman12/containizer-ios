#!/usr/bin/env bash
# Writes Core/GameRepairList.swift: which repairs of the engine are meant for which games. The engine itself does not know
# that, its authors keep the list in their own app. Their code prints it here, so nothing of it is copied by hand.
# Needs source (see fetch.sh) and a Swift compiler. Run it again for another release of the engine.
set -euo pipefail
cd "$(dirname "$0")"
theirs=source/app/Madeira
work=$(mktemp -d)
trap 'rm -rf "${work:?}"' EXIT

# Only the description of an option: the rest of that file are screens.
{
    echo 'import Foundation'
    sed -n '/^struct ConfigOption: /,/^}/p' "$theirs/ConfigCatalog.swift"
    echo 'enum ConfigCatalog {}'
} > "$work/option.swift"
cat > "$work/main.swift" <<'END'
enum MadeiraConfig {
    static func flag(_: String) -> Bool { true }
    static func get(_: String) -> String? { nil }
}
struct LogStore {
    static let shared = LogStore()
    func log(_: String) {}
}
// Without the part of the engine that talks to Steam, which Containizer does not have.
for repair in TestDefaults.autoWanted(ConfigCatalog.generated).sorted(by: { $0.name < $1.name }) where !repair.name.contains("_DOCK_") {
    print("    \(repair.name) \(repair.value) \(repair.games.split(separator: " ").joined(separator: " ").lowercased())")
}
END
swiftc -swift-version 5 -o "$work/list" "$work"/*.swift "$theirs"/{TestDefaults,ConfigCatalog.generated}.swift
{
    echo '// Made by Engine/game-repairs.sh from TestDefaults.swift and ConfigCatalog.generated.swift of Madeira 0.3.31 (GPL-3.0 or later).'
    echo
    echo 'extension GameRepairs {'
    echo '    /// Name and value for the engine, then the games: by program, by number in Steam or by folder. %20 is a space.'
    echo '    static let list = """'
    "$work/list"
    echo '    """'
    echo '}'
} > "$work/result"
mv "$work/result" ../Core/GameRepairList.swift
