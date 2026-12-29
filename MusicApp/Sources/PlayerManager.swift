import Foundation
import AVFoundation
import MediaPlayer
import Combine
import UIKit

final class PlayerManager: ObservableObject {
    @Published var songs: [Song] = []
    @Published var current: Song?
    @Published var isPlaying = false
    @Published var currentTime: Double = 0
    @Published var duration: Double = 0

    private var player: AVPlayer?
    private var timer: AnyCancellable?
    private let storeKey = "songs.v1"

    init() { load() }

    // MARK: 曲库持久化
    func load() {
        if let d = UserDefaults.standard.data(forKey: storeKey),
           let s = try? JSONDecoder().decode([Song].self, from: d) { songs = s }
    }
    func save() {
        if let d = try? JSONEncoder().encode(songs) { UserDefaults.standard.set(d, forKey: storeKey) }
    }
    func add(_ song: Song) { songs.append(song); save() }
    func remove(at offsets: IndexSet) { songs.remove(atOffsets: offsets); save() }

    // MARK: 本地导入（复制进 App 沙盒 Documents/Music）
    func importLocal(url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let fm = FileManager.default
        let dir = fm.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Music")
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let dest = dir.appendingPathComponent(url.lastPathComponent)
        if !fm.fileExists(atPath: dest.path) { try? fm.copyItem(at: url, to: dest) }
        // 同名 .lrc 自动配歌词
        var lyrics = ""
        let lrc = url.deletingPathExtension().appendingPathExtension("lrc")
        if let t = try? String(contentsOf: lrc, encoding: .utf8) { lyrics = t }
        add(Song(title: url.deletingPathExtension().lastPathComponent,
                 urlString: dest.path, isRemote: false, source: "本地", lyrics: lyrics))
    }

    // MARK: 网盘/直链导入
    /// 直链音频(mp3/m4a/aac/wav/flac)可直接流播；夸克/百度分享链无公开直链接口，
    /// 保存为条目，点击时跳对应 App/浏览器打开，用户下载后用「导入本地」加入。
    func importLink(_ raw: String, title: String) -> String {
        let link = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let u = URL(string: link), u.scheme?.hasPrefix("http") == true else { return "链接格式不对" }
        let host = u.host ?? ""
        let ext = u.pathExtension.lowercased()
        if ["mp3","m4a","aac","wav","flac","ogg"].contains(ext) {
            add(Song(title: title.isEmpty ? u.deletingPathExtension().lastPathComponent : title,
                     urlString: link, isRemote: true, source: "直链"))
            return "已加入，可直接播放"
        }
        let source = host.contains("quark") ? "夸克" : (host.contains("baidu") ? "百度网盘" : "网盘")
        add(Song(title: title.isEmpty ? "\(source)分享" : title,
                 urlString: link, isRemote: true, source: source))
        return "\(source)分享链已保存，点歌曲跳\(source)打开，下载后导入本地播放"
    }

    // MARK: 播放
    func play(_ song: Song) {
        guard let url = song.url else { return }
        // 网盘分享链不能直播，交给系统打开
        if song.source == "夸克" || song.source == "百度网盘" || song.source == "网盘" {
            UIApplication.shared.open(url); return
        }
        current = song
        player = AVPlayer(url: url)
        player?.play(); isPlaying = true
        timer?.cancel()
        timer = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()
            .sink { [weak self] _ in
                guard let self, let p = self.player else { return }
                self.currentTime = p.currentTime().seconds.isFinite ? p.currentTime().seconds : 0
                if let d = p.currentItem?.duration.seconds, d.isFinite { self.duration = d }
                self.isPlaying = p.rate > 0
            }
        updateNowPlaying(song)
    }
    func toggle() {
        guard let p = player else { if let c = current { play(c) }; return }
        if p.rate > 0 { p.pause() } else { p.play() }
        isPlaying = p.rate > 0
    }
    func seek(to t: Double) { player?.seek(to: CMTime(seconds: t, preferredTimescale: 600)) }
    func next() {
        guard let c = current, let i = songs.firstIndex(of: c), !songs.isEmpty else { return }
        play(songs[(i + 1) % songs.count])
    }
    func previous() {
        guard let c = current, let i = songs.firstIndex(of: c), !songs.isEmpty else { return }
        play(songs[(i - 1 + songs.count) % songs.count])
    }
    private func updateNowPlaying(_ song: Song) {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: song.title,
            MPMediaItemPropertyArtist: song.source
        ]
    }
}
