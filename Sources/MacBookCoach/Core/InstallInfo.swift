import Foundation

/// Wat de installer (of Scripts/build.sh) achterlaat in Application Support:
/// waar de bron staat en welke versie er geïnstalleerd is. Zonder dit bestand
/// weet de app niet waar hij vandaan komt en biedt hij geen update aan.
struct InstallInfo: Codable {
    var sourcePath: String?
    var version: String?
    var installedAt: String?

    static func load() -> InstallInfo? {
        guard let data = try? Data(contentsOf: Paths.installFile) else { return nil }
        return decode(data)
    }

    static func decode(_ data: Data) -> InstallInfo? {
        try? JSONDecoder().decode(InstallInfo.self, from: data)
    }

    static func write(_ info: InstallInfo, to url: URL) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(info) else { return }
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? data.write(to: url, options: .atomic)
    }

    func save() {
        InstallInfo.write(self, to: Paths.installFile)
    }
}
