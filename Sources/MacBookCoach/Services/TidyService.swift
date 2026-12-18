import Foundation
import UniformTypeIdentifiers

struct TidyResult {
    var movedPerFolder: [String: Int] = [:]
    var total: Int = 0
    var skipped: Int = 0
    var failed: Int = 0
    /// Mappen waar de coach niet in mocht kijken (toegang geweigerd).
    var unreadable: [String] = []
}

/// Sorteert losse bestanden in de gekozen mappen (Downloads, Bureaublad,
/// Documenten, …) in submappen: Afbeeldingen, Video's, Documenten en Audio.
enum TidyService {
    static let folderNames = ["Afbeeldingen", "Video's", "Documenten", "Audio"]
    private static let partialExtensions: Set<String> = ["download", "crdownload", "part", "tmp", "partial"]

    enum Category: String, CaseIterable {
        case images = "Afbeeldingen"
        case video = "Video's"
        case documents = "Documenten"
        case audio = "Audio"
    }

    /// Expliciete lijst per categorie: werkt altijd, ook als Launch Services
    /// een extensie niet kent. Onbekende extensies vallen terug op UTType.
    private static let byExtension: [String: Category] = {
        var map: [String: Category] = [:]
        let images = ["png", "jpg", "jpeg", "gif", "heic", "heif", "webp", "bmp", "tiff", "tif",
                      "svg", "psd", "raw", "cr2", "cr3", "nef", "arw", "dng", "avif", "icns", "ico"]
        let video = ["mp4", "mov", "m4v", "avi", "mkv", "webm", "wmv", "flv", "mpg", "mpeg", "3gp", "ts"]
        let audio = ["mp3", "wav", "m4a", "aac", "flac", "ogg", "aiff", "aif", "opus", "wma", "mid", "midi"]
        let documents = ["pdf", "doc", "docx", "txt", "rtf", "rtfd", "odt", "pages", "md", "markdown",
                         "csv", "xls", "xlsx", "numbers", "ppt", "pptx", "key", "epub", "html", "htm",
                         "xml", "json", "yaml", "yml", "tex", "zip", "rar", "7z", "tar", "gz"]
        for ext in images { map[ext] = .images }
        for ext in video { map[ext] = .video }
        for ext in audio { map[ext] = .audio }
        for ext in documents { map[ext] = .documents }
        return map
    }()

    static func category(for url: URL) -> Category? {
        let ext = url.pathExtension.lowercased()
        guard !ext.isEmpty, !partialExtensions.contains(ext) else { return nil }

        if let known = byExtension[ext] { return known }

        // Terugval op de systeemkennis, voor extensies die hier niet in staan.
        guard let type = UTType(filenameExtension: ext) else { return nil }
        if type.conforms(to: .image) { return .images }
        if type.conforms(to: .movie) || type.conforms(to: .video) { return .video }
        if type.conforms(to: .audio) { return .audio }
        return nil
    }

    static func tidy(folders: [URL], dryRun: Bool = false) -> TidyResult {
        var result = TidyResult()
        let fm = FileManager.default

        for folder in folders {
            var isDirectory: ObjCBool = false
            guard fm.fileExists(atPath: folder.path, isDirectory: &isDirectory), isDirectory.boolValue
            else { continue }

            let entries: [URL]
            do {
                entries = try fm.contentsOfDirectory(
                    at: folder,
                    includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey, .contentModificationDateKey],
                    options: [.skipsHiddenFiles]
                )
            } catch {
                // Geen toestemming (Privacy en beveiliging) of niet te lezen.
                result.unreadable.append(folder.standardizedFileURL.path)
                continue
            }

            for file in entries {
                let name = file.lastPathComponent
                guard !name.hasPrefix(".") else { result.skipped += 1; continue }
                guard !folderNames.contains(name) else { continue }

                let values = try? file.resourceValues(forKeys: [
                    .isDirectoryKey, .isSymbolicLinkKey, .contentModificationDateKey
                ])
                if values?.isDirectory == true || values?.isSymbolicLink == true {
                    result.skipped += 1
                    continue
                }

                // Bestand dat nu geschreven wordt (download/bewerking) laten staan.
                if let modified = values?.contentModificationDate,
                   Date().timeIntervalSince(modified) < 5 {
                    result.skipped += 1
                    continue
                }

                guard let category = category(for: file) else {
                    result.skipped += 1
                    continue
                }

                let destinationFolder = folder.appendingPathComponent(category.rawValue, isDirectory: true)
                if dryRun {
                    result.movedPerFolder[category.rawValue, default: 0] += 1
                    result.total += 1
                    continue
                }

                do {
                    try fm.createDirectory(at: destinationFolder, withIntermediateDirectories: true)
                    let destination = uniqueDestination(in: destinationFolder, fileName: name)
                    try fm.moveItem(at: file, to: destination)
                    result.movedPerFolder[category.rawValue, default: 0] += 1
                    result.total += 1
                } catch {
                    result.failed += 1
                }
            }
        }
        return result
    }

    static func uniqueDestination(in folder: URL, fileName: String) -> URL {
        let fm = FileManager.default
        var candidate = folder.appendingPathComponent(fileName)
        guard fm.fileExists(atPath: candidate.path) else { return candidate }

        let base = (fileName as NSString).deletingPathExtension
        let ext = (fileName as NSString).pathExtension
        var index = 2
        while fm.fileExists(atPath: candidate.path) {
            let name = ext.isEmpty ? "\(base) \(index)" : "\(base) \(index).\(ext)"
            candidate = folder.appendingPathComponent(name)
            index += 1
            if index > 999 { break }
        }
        return candidate
    }
}
