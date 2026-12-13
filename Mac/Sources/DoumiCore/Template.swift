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

    public var domain: String {
        for raw in sourceURLs(forFile: url.path) {
            if let parsed = URL(string: raw), let host = parsed.host?.lowercased(), !host.isEmpty {
                return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
            }
        }
        return "unknown"
    }

    public var kind: String {
        Self.fileKindCategory(forExtension: ext)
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
            return "Images"
        case "mp4", "mov", "mkv", "avi", "wmv", "flv", "webm", "m4v", "mpg", "mpeg", "3gp":
            return "Videos"
        case "mp3", "wav", "flac", "aac", "ogg", "m4a", "wma", "aiff", "aif",
             "opus", "alac", "mid", "midi":
            return "Audio"
        case "pdf", "doc", "docx", "txt", "rtf", "rtfd", "md", "markdown",
             "pages", "odt", "tex", "org":
            return "Documents"
        case "xls", "xlsx", "csv", "tsv", "numbers", "ods":
            return "Spreadsheets"
        case "ppt", "pptx", "key", "odp":
            return "Presentations"
        case "zip", "tar", "gz", "tgz", "bz2", "xz", "7z", "rar", "zst", "lz4", "cab":
            return "Archives"
        case "dmg", "pkg", "mpkg", "iso", "app", "ipa", "apk", "msi", "exe", "deb", "rpm":
            return "Installers"
        case "swift", "py", "js", "ts", "jsx", "tsx", "rs", "go", "c", "h",
             "cpp", "hpp", "cc", "m", "mm", "java", "kt", "rb", "php", "sh",
             "bash", "zsh", "fish", "html", "htm", "css", "scss", "less",
             "json", "yaml", "yml", "toml", "xml", "sql", "graphql", "proto",
             "zig", "lua", "pl", "r", "scala", "dart", "ex", "exs", "hs", "ml", "clj":
            return "Code"
        case "psd", "psb", "ai", "sketch", "fig", "xd", "eps", "svg", "indd",
             "afdesign", "afphoto", "blend", "obj", "fbx", "stl", "usdz":
            return "Design"
        case "ttf", "otf", "woff", "woff2", "eot", "dfont", "ttc":
            return "Fonts"
        case "epub", "mobi", "azw", "azw3", "fb2", "cbz", "cbr":
            return "Ebooks"
        default:
            return "Other"
        }
    }
}

private let englishMonthNames = [
    "January", "February", "March", "April", "May", "June",
    "July", "August", "September", "October", "November", "December",
]

private let englishMonthShortNames = [
    "Jan", "Feb", "Mar", "Apr", "May", "Jun",
    "Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
]

public func expandTemplate(_ template: String, context: TemplateContext) -> String {
    guard template.contains("{") else { return template }

    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = .current

    let mod = cal.dateComponents([.year, .month, .day, .hour, .minute, .second], from: context.modDate)
    let cre = cal.dateComponents([.year, .month, .day], from: context.creDate)

    let modY = mod.year ?? 1970
    let modM = mod.month ?? 1
    let modD = mod.day ?? 1
    let modH = mod.hour ?? 0
    let modMin = mod.minute ?? 0
    let modSec = mod.second ?? 0

    let creY = cre.year ?? 1970
    let creM = cre.month ?? 1
    let creD = cre.day ?? 1

    let monthIdx = max(0, min(11, modM - 1))
    let quarter = "Q\(((modM - 1) / 3) + 1)"

    let p2: (Int) -> String = { String(format: "%02d", $0) }
    let p4: (Int) -> String = { String(format: "%04d", $0) }

    let modDateStr = "\(p4(modY))-\(p2(modM))-\(p2(modD))"
    let modTimeStr = "\(p2(modH))-\(p2(modMin))-\(p2(modSec))"
    let creDateStr = "\(p4(creY))-\(p2(creM))-\(p2(creD))"

    var result = template
    let replacements: [(String, String)] = [
        ("{filename}",      context.filename),
        ("{name}",          context.stem),
        ("{stem}",          context.stem),
        ("{ext}",           context.ext),
        ("{ext_lower}",     context.ext.lowercased()),
        ("{ext_upper}",     context.ext.uppercased()),
        ("{size}",          String(context.fileSize)),
        ("{year}",          p4(modY)),
        ("{month}",         p2(modM)),
        ("{month_name}",    englishMonthNames[monthIdx]),
        ("{month_short}",   englishMonthShortNames[monthIdx]),
        ("{quarter}",       quarter),
        ("{day}",           p2(modD)),
        ("{hour}",          p2(modH)),
        ("{minute}",        p2(modMin)),
        ("{date}",          modDateStr),
        ("{time}",          modTimeStr),
        ("{created_year}",  p4(creY)),
        ("{created_month}", p2(creM)),
        ("{created_day}",   p2(creD)),
        ("{created_date}",  creDateStr),
        ("{parent}",        context.parent),
        ("{kind}",          context.kind),
    ]

    for (token, value) in replacements where result.contains(token) {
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
