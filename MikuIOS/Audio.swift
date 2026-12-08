import SwiftUI
import AVFoundation
import MediaPlayer

struct LocalTrack: Identifiable, Codable {
    var id = UUID()
    var title: String
    var filename: String
}

@MainActor
final class MikuAudioManager: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published var tracks: [LocalTrack] = []
    @Published var currentIndex = 0
    @Published var isPlaying = false
    @Published var currentTime: TimeInterval = 0
    @Published var duration: TimeInterval = 1

    private var player: AVAudioPlayer?
    private var timer: Timer?

    var currentTitle: String? { tracks.indices.contains(currentIndex) ? tracks[currentIndex].title : nil }

    override init() {
        super.init()
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)
        setupRemoteCommands()
        if let data = UserDefaults.standard.data(forKey: "miku_tracks"),
           let decoded = try? JSONDecoder().decode([LocalTrack].self, from: data) {
            tracks = decoded.filter { FileManager.default.fileExists(atPath: docsDir.appendingPathComponent($0.filename).path) }
        }
    }

    private var docsDir: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0] }

    private func save() {
        if let data = try? JSONEncoder().encode(tracks) { UserDefaults.standard.set(data, forKey: "miku_tracks") }
    }

    private func setupRemoteCommands() {
        let cc = MPRemoteCommandCenter.shared()
        cc.playCommand.addTarget { [weak self] _ in Task { @MainActor in self?.play() }; return .success }
        cc.pauseCommand.addTarget { [weak self] _ in Task { @MainActor in self?.pause() }; return .success }
        cc.nextTrackCommand.addTarget { [weak self] _ in Task { @MainActor in self?.next() }; return .success }
        cc.previousTrackCommand.addTarget { [weak self] _ in Task { @MainActor in self?.prev() }; return .success }
        cc.changePlaybackPositionCommand.addTarget { [weak self] e in
            if let e = e as? MPChangePlaybackPositionCommandEvent { let t = e.positionTime; Task { @MainActor in self?.seek(t) } }
            return .success
        }
    }

    func importAudio(from urls: [URL]) {
        for url in urls {
            let secured = url.startAccessingSecurityScopedResource()
            defer { if secured { url.stopAccessingSecurityScopedResource() } }
            let name = url.deletingPathExtension().lastPathComponent
            let dest = UUID().uuidString + "." + url.pathExtension
            if (try? FileManager.default.copyItem(at: url, to: docsDir.appendingPathComponent(dest))) != nil {
                tracks.append(LocalTrack(title: name, filename: dest))
            }
        }
        save()
        if !tracks.isEmpty { select(tracks.count - 1) }
    }

    func select(_ index: Int) {
        guard tracks.indices.contains(index) else { return }
        currentIndex = index
        guard let p = try? AVAudioPlayer(contentsOf: docsDir.appendingPathComponent(tracks[index].filename)) else { return }
        p.delegate = self
        p.prepareToPlay()
        player = p
        duration = max(1, p.duration)
        currentTime = 0
        play()
    }

    func play() {
        guard let p = player else { if !tracks.isEmpty { select(currentIndex) }; return }
        p.play()
        isPlaying = true
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, let pl = self.player else { return }
                self.currentTime = pl.currentTime
            }
        }
        updateNowPlaying()
    }

    func pause() { player?.pause(); isPlaying = false; updateNowPlaying() }
    func toggle() { isPlaying ? pause() : play() }
    func next() { guard !tracks.isEmpty else { return }; select((currentIndex + 1) % tracks.count) }
    func prev() { guard !tracks.isEmpty else { return }; select((currentIndex - 1 + tracks.count) % tracks.count) }

    func seek(_ t: TimeInterval) {
        player?.currentTime = max(0, min(t, duration))
        currentTime = player?.currentTime ?? t
        updateNowPlaying()
    }

    func remove(at index: Int) {
        guard tracks.indices.contains(index) else { return }
        let wasCurrent = index == currentIndex
        try? FileManager.default.removeItem(at: docsDir.appendingPathComponent(tracks[index].filename))
        tracks.remove(at: index)
        if wasCurrent { player?.stop(); player = nil; isPlaying = false; currentTime = 0 }
        if currentIndex >= tracks.count { currentIndex = max(0, tracks.count - 1) }
        else if index < currentIndex { currentIndex -= 1 }
        save()
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.next() }
    }

    private func updateNowPlaying() {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: currentTitle ?? "Miku",
            MPMediaItemPropertyArtist: "Miku",
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
        ]
    }
}
