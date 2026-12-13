public import Foundation

public struct TemplateContext: Sendable {
    public let url: URL
    public let modDate: Date
    public let creDate: Date
    public let fileSize: Int

    public var filename: String { url.lastPathComponent }
    public var stem: String { url.deletingPathExtension().lastPathComponent }
    public var ext: String { url.pathExtension }
    public var parent: String { url.deletingLastPathComponent().lastPathComponent }
    public var kind: String { Self.fileKindCategory(forExtension: ext) }

    public var domain: String {
        for raw in sourceURLs(forFile: url.path) {
            if let host = URL(string: raw)?.host?.lowercased(), !host.isEmpty {
                return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
            }
        }
        return "unknown"
    }

    public init(url: URL) {
        self.url = url
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        self.modDate = attrs?[.modificationDate] as? Date ?? Date()
        self.creDate = attrs?[.creationDate] as? Date ?? Date()
        self.fileSize = attrs?[.size] as? Int ?? 0
    }

    public static func fileKindCategory(forExtension ext: String) -> String {
        switch ext.lowercased() {
        case "jpg", "jpeg", "png", "gif", "webp", "heic", "heif", "tiff", "tif",
             "bmp", "raw", "cr2", "nef", "arw", "dng", "ico", "avif", "jxl":
            "Images"
        case "mp4", "mov", "mkv", "avi", "wmv", "flv", "webm", "m4v", "mpg", "mpeg", "3gp":
            "Videos"
        case "mp3", "wav", "flac", "aac", "ogg", "m4a", "wma", "aiff", "aif", "opus", "alac", "mid", "midi":
            "Audio"
        case "pdf", "doc", "docx", "txt", "rtf", "rtfd", "md", "markdown", "pages", "odt", "tex", "org":
            "Documents"
        case "xls", "xlsx", "csv", "tsv", "numbers", "ods":
            "Spreadsheets"
        case "ppt", "pptx", "key", "odp":
            "Presentations"
        case "zip", "tar", "gz", "tgz", "bz2", "xz", "7z", "rar", "zst", "lz4", "cab":
            "Archives"
        case "dmg", "pkg", "mpkg", "iso", "app", "ipa", "apk", "msi", "exe", "deb", "rpm":
            "Installers"
        case "swift", "py", "js", "ts", "jsx", "tsx", "rs", "go", "c", "h", "cpp", "hpp", "cc",
             "m", "mm", "java", "kt", "rb", "php", "sh", "bash", "zsh", "fish", "html", "htm",
             "css", "scss", "less", "json", "yaml", "yml", "toml", "xml", "sql", "graphql",
             "proto", "zig", "lua", "pl", "r", "scala", "dart", "ex", "exs", "hs", "ml", "clj":
            "Code"
        case "psd", "psb", "ai", "sketch", "fig", "xd", "eps", "svg", "indd",
             "afdesign", "afphoto", "blend", "obj", "fbx", "stl", "usdz":
            "Design"
        case "ttf", "otf", "woff", "woff2", "eot", "dfont", "ttc":
            "Fonts"
        case "epub", "mobi", "azw", "azw3", "fb2", "cbz", "cbr":
            "Ebooks"
        default:
            "Other"
        }
    }
}

private let monthNames = ["January", "February", "March", "April", "May", "June",
                          "July", "August", "September", "October", "November", "December"]
private let monthShorts = ["Jan", "Feb", "Mar", "Apr", "May", "Jun",
                           "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

public func expandTemplate(_ template: String, context: TemplateContext) -> String {
    guard template.contains("{") else { return template }
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = .current
    let m = cal.dateComponents([.year, .month, .day, .hour, .minute, .second], from: context.modDate)
    let c = cal.dateComponents([.year, .month, .day], from: context.creDate)

    let p2: (Int) -> String = { String(format: "%02d", $0) }
    let p4: (Int) -> String = { String(format: "%04d", $0) }
    let mY = m.year ?? 1970, mM = m.month ?? 1, mD = m.day ?? 1
    let mH = m.hour ?? 0, mMin = m.minute ?? 0, mSec = m.second ?? 0
    let cY = c.year ?? 1970, cM = c.month ?? 1, cD = c.day ?? 1
    let mIdx = max(0, min(11, mM - 1))

    let tokens: [(String, String)] = [
        ("{filename}", context.filename), ("{name}", context.stem), ("{stem}", context.stem),
        ("{ext}", context.ext), ("{ext_lower}", context.ext.lowercased()), ("{ext_upper}", context.ext.uppercased()),
        ("{size}", String(context.fileSize)), ("{parent}", context.parent), ("{kind}", context.kind),
        ("{year}", p4(mY)), ("{month}", p2(mM)), ("{day}", p2(mD)),
        ("{month_name}", monthNames[mIdx]), ("{month_short}", monthShorts[mIdx]),
        ("{quarter}", "Q\(((mM - 1) / 3) + 1)"),
        ("{hour}", p2(mH)), ("{minute}", p2(mMin)),
        ("{date}", "\(p4(mY))-\(p2(mM))-\(p2(mD))"), ("{time}", "\(p2(mH))-\(p2(mMin))-\(p2(mSec))"),
        ("{created_year}", p4(cY)), ("{created_month}", p2(cM)), ("{created_day}", p2(cD)),
        ("{created_date}", "\(p4(cY))-\(p2(cM))-\(p2(cD))"),
    ]

    var result = template
    for (token, value) in tokens where result.contains(token) {
        result = result.replacingOccurrences(of: token, with: value)
    }
    if result.contains("{domain}") {
        result = result.replacingOccurrences(of: "{domain}", with: context.domain)
    }
    return result
}

public func expandPath(_ path: String, context: TemplateContext) -> String {
    (expandTemplate(path, context: context) as NSString).expandingTildeInPath
}
