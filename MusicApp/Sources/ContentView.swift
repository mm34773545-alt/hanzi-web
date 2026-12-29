import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct ContentView: View {
    @EnvironmentObject var player: PlayerManager
    @State private var showImporter = false
    @State private var showLinkSheet = false
    @State private var showLyrics = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if player.songs.isEmpty {
                    ContentUnavailableView("还没有歌", systemImage: "music.note.list",
                        description: Text("点右上角导入本地音乐，或粘贴 mp3/wav 直链在线听"))
                        .frame(maxHeight: .infinity)
                } else {
                    List {
                        ForEach(player.songs) { song in
                            Button { player.play(song) } label: {
                                HStack {
                                    Image(systemName: player.current == song && player.isPlaying ? "speaker.wave.2.fill" : "music.note")
                                    VStack(alignment: .leading) {
                                        Text(song.title).foregroundStyle(.primary)
                                        Text(song.source).font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if song.source != "本地" && song.source != "直链" {
                                        Image(systemName: "arrow.up.forward.app").foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                        .onDelete { player.remove(at: $0) }
                    }
                }
                if let cur = player.current { playerBar(cur) }
            }
            .navigationTitle("听歌")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("导入本地音乐", systemImage: "folder") { showImporter = true }
                        Button("在线直链听歌", systemImage: "link") { showLinkSheet = true }
                    } label: { Image(systemName: "plus") }
                }
            }
            .fileImporter(isPresented: $showImporter,
                          allowedContentTypes: [.audio, .mp3, .mpeg4Audio, .wav],
                          allowsMultipleSelection: true) { result in
                if case .success(let urls) = result { urls.forEach { player.importLocal(url: $0) } }
            }
            .sheet(isPresented: $showLinkSheet) { NetdiskImportView() }
            .sheet(isPresented: $showLyrics) { LyricsView() }
        }
    }

    @ViewBuilder private func playerBar(_ cur: Song) -> some View {
        VStack(spacing: 6) {
            Slider(value: Binding(get: { player.currentTime },
                                  set: { player.seek(to: $0) }),
                   in: 0...max(player.duration, 1))
            HStack {
                Text(fmt(player.currentTime)).font(.caption).monospacedDigit()
                Spacer()
                Button { player.previous() } label: { Image(systemName: "backward.fill") }
                Button { player.toggle() } label: {
                    Image(systemName: player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 40))
                }
                Button { player.next() } label: { Image(systemName: "forward.fill") }
                Spacer()
                Text(fmt(player.duration)).font(.caption).monospacedDigit()
            }
            if player.isBuffering {
                HStack(spacing: 6) { ProgressView(); Text("在线缓冲中…").font(.caption).foregroundStyle(.secondary) }
            }
            if !player.errorMessage.isEmpty {
                Text(player.errorMessage).font(.caption).foregroundStyle(.red)
            }
            HStack {
                Text(cur.title).lineLimit(1).font(.subheadline)
                Spacer()
                Button("歌词") { showLyrics = true }
            }
        }
        .padding()
        .background(.ultraThinMaterial)
    }
    private func fmt(_ t: Double) -> String {
        guard t.isFinite else { return "0:00" }
        return String(format: "%d:%02d", Int(t) / 60, Int(t) % 60)
    }
}

struct NetdiskImportView: View {
    @EnvironmentObject var player: PlayerManager
    @Environment(\.dismiss) var dismiss
    @State private var link = ""
    @State private var title = ""
    @State private var msg = ""
    @State private var forceDirect = false
    var body: some View {
        NavigationStack {
            Form {
                Section("链接") {
                    TextField("粘贴 mp3 / wav / m4a / m3u8 直链", text: $link, axis: .vertical)
                        .autocapitalization(.none).keyboardType(.URL)
                    TextField("歌名（可选）", text: $title)
                }
                Section {
                    Toggle("这是直链音频（无后缀链接勾选）", isOn: $forceDirect)
                    Button("从剪贴板粘贴") { link = UIPasteboard.general.string ?? link }
                    Button("添加并立即播放") {
                        msg = player.importLink(link, title: title, forceDirect: forceDirect, playNow: true)
                        if msg.contains("已加入") { dismiss() }
                    }
                    Button("只添加不播放") { msg = player.importLink(link, title: title, forceDirect: forceDirect) }
                    if !msg.isEmpty { Text(msg).font(.footnote).foregroundStyle(.secondary) }
                } footer: {
                    Text("在线直链：mp3/wav/m4a/aac/flac/m3u8 链接粘贴即可在线播放、后台播放。夸克/百度分享链没有公开直链接口，不能直连播放，保存后点歌曲跳对应 App，下载后再导入本地。")
                }
            }
            .navigationTitle("在线直链听歌")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("完成") { dismiss() } } }
        }
    }
}

struct LyricsView: View {
    @EnvironmentObject var player: PlayerManager
    @State private var paste = ""
    var lines: [LyricLine] { LRCParser.parse(player.current?.lyrics ?? "") }
    var body: some View {
        NavigationStack {
            Group {
                if lines.isEmpty {
                    VStack(spacing: 12) {
                        Text("这首歌还没有歌词").foregroundStyle(.secondary)
                        TextEditor(text: $paste).frame(height: 160)
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(.quaternary))
                        Button("保存歌词（支持 LRC 时间轴）") {
                            guard let cur = player.current,
                                  let i = player.songs.firstIndex(of: cur) else { return }
                            player.songs[i].lyrics = paste
                            player.current?.lyrics = paste
                            player.save()
                        }.buttonStyle(.borderedProminent)
                    }.padding()
                } else {
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(spacing: 14) {
                                ForEach(lines) { line in
                                    let active = isActive(line)
                                    Text(line.text)
                                        .font(active ? .title3.bold() : .body)
                                        .foregroundStyle(active ? .primary : .secondary)
                                        .id(line.id)
                                        .onTapGesture { player.seek(to: line.time) }
                                }
                            }.padding()
                        }
                        .onChange(of: player.currentTime) { _, _ in
                            if let cur = lines.last(where: { $0.time <= player.currentTime }) {
                                withAnimation { proxy.scrollTo(cur.id, anchor: .center) }
                            }
                        }
                    }
                }
            }
            .navigationTitle(player.current?.title ?? "歌词")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
    private func isActive(_ line: LyricLine) -> Bool {
        guard let idx = lines.firstIndex(where: { $0.id == line.id }) else { return false }
        let next = idx + 1 < lines.count ? lines[idx + 1].time : .infinity
        return player.currentTime >= line.time && player.currentTime < next
    }
}
