// 文字列カタログのずれを調べる(scripts/check-localization.sh から呼ぶ)。
//
// 使い方: swift localization-catalog.swift <元のカタログ> <同期したカタログ> [--write]
//
// 「同期したカタログ」は、元のカタログのコピーに `xcstringstool sync` をかけたもの。
// 次のどれかがあれば、キーを出して失敗で終わる。
// - 同期したほうにだけあるキー(コードにあって、カタログにない)
// - 同期したほうで stale のキー(カタログにあって、コードにない)
// - 元にあって、同期したほうにないキー(訳のないキーは、コードから消えると stale にならずに消える)
// `--write` を付けると、元のカタログを同期したもので置き換える。
// そのとき、`ja` の値がないキーに `ja`(キー、意味のキーでは既定の文)を足し、stale のキーは消す。
import Foundation

func load(_ path: String) -> [String: Any] {
    guard let data = FileManager.default.contents(atPath: path),
          let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    else {
        FileHandle.standardError.write(Data("読めません: \(path)\n".utf8))
        exit(2)
    }
    return json
}

let arguments = Array(CommandLine.arguments.dropFirst())
let write = arguments.contains("--write")
let paths = arguments.filter { !$0.hasPrefix("--") }
guard paths.count == 2 else {
    FileHandle.standardError.write(Data("使い方: localization-catalog.swift <元> <同期したもの> [--write]\n".utf8))
    exit(2)
}

let original = load(paths[0])
var synced = load(paths[1])
let originalStrings = original["strings"] as? [String: Any] ?? [:]
var syncedStrings = synced["strings"] as? [String: Any] ?? [:]

let added = syncedStrings.keys.filter { originalStrings[$0] == nil }.sorted()
let stale = syncedStrings.filter { ($0.value as? [String: Any])?["extractionState"] as? String == "stale" }.keys.sorted()
let removed = originalStrings.keys.filter { syncedStrings[$0] == nil }.sorted()

func report(_ title: String, _ keys: [String]) {
    guard !keys.isEmpty else { return }
    print("\(title)(\(keys.count) 件)")
    for key in keys { print("  \(key)") }
}

if !write {
    report("コードにあって、カタログにないキー", added)
    report("カタログにあって、コードにない(stale)キー", stale)
    report("カタログにあって、コードにないキー(訳なし)", removed)
    if added.isEmpty && stale.isEmpty && removed.isEmpty {
        print("カタログとコードは合っています")
        exit(0)
    }
    exit(1)
}

// 書き込み
for key in stale { syncedStrings[key] = nil }
for (key, value) in syncedStrings {
    guard var entry = value as? [String: Any] else { continue }
    var localizations = entry["localizations"] as? [String: Any] ?? [:]
    if localizations["ja"] == nil {
        localizations["ja"] = ["stringUnit": ["state": "translated", "value": key]]
    } else if var ja = localizations["ja"] as? [String: Any],
              var unit = ja["stringUnit"] as? [String: Any],
              unit["state"] as? String != "translated" {
        unit["state"] = "translated"
        ja["stringUnit"] = unit
        localizations["ja"] = ja
    }
    entry["localizations"] = localizations
    syncedStrings[key] = entry
}
synced["strings"] = syncedStrings
let output = try JSONSerialization.data(
    withJSONObject: synced, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
try (output + Data("\n".utf8)).write(to: URL(fileURLWithPath: paths[0]))
report("追加したキー", added)
report("消したキー", stale + removed)
print("カタログを更新しました")
