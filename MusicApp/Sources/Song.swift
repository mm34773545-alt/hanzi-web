import Foundation

struct Song: Identifiable, Codable, Hashable {
    var id = UUID()
    var title: String
    var urlString: String          // 本地文件路径 或 直链URL
    var isRemote: Bool = false
    var source: String = "本地"     // 本地 / 直链 / 夸克 / 百度网盘
    var lyrics: String = ""         // LRC原文
    var url: URL? { isRemote ? URL(string: urlString) : URL(fileURLWithPath: urlString) }
}

struct LyricLine: Identifiable {
    let id = UUID(); let time: Double; let text: String
}

enum LRCParser {
    static func parse(_ raw: String) -> [LyricLine] {
        var out: [LyricLine] = []
        for line in raw.split(separator: "\n") {
            // [mm:ss.xx]歌词
            guard line.hasPrefix("["), let close = line.firstIndex(of: "]") else { continue }
            let stamp = line[line.index(after: line.startIndex)..<close]
            let parts = stamp.split(separator: ":")
            guard parts.count == 2, let m = Double(parts[0]), let s = Double(parts[1]) else { continue }
            let text = String(line[line.index(after: close)...]).trimmingCharacters(in: .whitespaces)
            if !text.isEmpty { out.append(LyricLine(time: m * 60 + s, text: text)) }
        }
        return out.sorted { $0.time < $1.time }
    }
}
