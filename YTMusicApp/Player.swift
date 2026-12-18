import Foundation
import AVFoundation
import MediaPlayer
import UIKit

final class Player: ObservableObject {
    enum RepeatMode {
        case off
        case all
        case one
    }

    @Published private(set) var current: Song?
    @Published private(set) var isPlaying = false
    @Published private(set) var currentTime: Double = 0
    @Published private(set) var duration: Double = 0
    @Published private(set) var shuffle = false
    @Published private(set) var repeatMode: RepeatMode = .off

    private let player = AVPlayer()
    private var queue: [Song] = []
    private var order: [Int] = []
    private var position = 0
    private var isScrubbing = false
    private var timeObserver: Any?
    private var observers: [NSObjectProtocol] = []
    private var cachedArtwork: (id: String, artwork: MPMediaItemArtwork)?

    init() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        setupRemoteCommands()
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.5, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            self?.tick(time)
        }
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: nil, queue: .main) { [weak self] _ in
            self?.itemEnded()
        })
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            self?.handleInterruption(note)
        })
    }

    func play(_ song: Song, in list: [Song]) {
        if current?.id == song.id {
            togglePlay()
            return
        }
        queue = list
        let index = list.firstIndex(where: { $0.id == song.id }) ?? 0
        buildOrder(startingAt: index)
        load(at: position, autoplay: true)
    }

    func playAll(_ list: [Song], shuffled: Bool) {
        guard !list.isEmpty else { return }
        shuffle = shuffled
        queue = list
        let start = shuffled ? Int.random(in: 0..<list.count) : 0
        buildOrder(startingAt: start)
        load(at: position, autoplay: true)
    }

    func togglePlay() {
        guard current != nil else { return }
        if isPlaying {
            pause()
        } else {
            resume()
        }
    }

    func resume() {
        guard current != nil else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        player.play()
        isPlaying = true
        updateNowPlaying()
    }

    func pause() {
        player.pause()
        isPlaying = false
        updateNowPlaying()
    }

    func next() {
        guard !order.isEmpty else { return }
        if position + 1 < order.count {
            load(at: position + 1, autoplay: true)
        } else if repeatMode == .all {
            if shuffle {
                order.shuffle()
            }
            load(at: 0, autoplay: true)
        } else {
            pause()
            seek(to: 0)
        }
    }

    func previous() {
        guard !order.isEmpty else { return }
        if currentTime > 3 {
            seek(to: 0)
        } else if position > 0 {
            load(at: position - 1, autoplay: true)
        } else if repeatMode == .all {
            load(at: order.count - 1, autoplay: true)
        } else {
            seek(to: 0)
        }
    }

    func seek(to seconds: Double) {
        currentTime = seconds
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600))
        updateNowPlaying()
    }

    func beginScrubbing() {
        isScrubbing = true
    }

    func endScrubbing(at seconds: Double) {
        isScrubbing = false
        seek(to: seconds)
    }

    func toggleShuffle() {
        shuffle.toggle()
        guard let playing = current, let index = queue.firstIndex(where: { $0.id == playing.id }) else { return }
        buildOrder(startingAt: index)
    }

    func cycleRepeat() {
        switch repeatMode {
        case .off:
            repeatMode = .all
        case .all:
            repeatMode = .one
        case .one:
            repeatMode = .off
        }
    }

    func refresh(_ song: Song) {
        if let index = queue.firstIndex(where: { $0.id == song.id }) {
            queue[index] = song
        }
        if current?.id == song.id {
            current = song
            cachedArtwork = nil
            updateNowPlaying()
        }
    }

    func remove(_ song: Song) {
        if current?.id == song.id {
            stop()
        }
        guard let index = queue.firstIndex(where: { $0.id == song.id }) else { return }
        let playingID = current?.id
        queue.remove(at: index)
        order = order.filter { $0 != index }.map { $0 > index ? $0 - 1 : $0 }
        if let playingID,
           let queueIndex = queue.firstIndex(where: { $0.id == playingID }),
           let newPosition = order.firstIndex(of: queueIndex) {
            position = newPosition
        }
    }

    func stop() {
        player.pause()
        player.replaceCurrentItem(with: nil)
        current = nil
        isPlaying = false
        currentTime = 0
        duration = 0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    private func buildOrder(startingAt index: Int) {
        var indices = Array(queue.indices)
        if shuffle {
            indices.removeAll { $0 == index }
            indices.shuffle()
            indices.insert(index, at: 0)
            order = indices
            position = 0
        } else {
            order = indices
            position = index
        }
    }

    private func load(at newPosition: Int, autoplay: Bool) {
        guard order.indices.contains(newPosition), queue.indices.contains(order[newPosition]) else {
            stop()
            return
        }
        position = newPosition
        let song = queue[order[newPosition]]
        player.replaceCurrentItem(with: AVPlayerItem(url: Storage.songURL(song)))
        current = song
        currentTime = 0
        duration = song.duration
        if autoplay {
            resume()
        } else {
            updateNowPlaying()
        }
    }

    private func tick(_ time: CMTime) {
        if !isScrubbing {
            let seconds = time.seconds
            currentTime = seconds.isFinite ? seconds : 0
        }
        if let item = player.currentItem, item.status == .readyToPlay {
            let seconds = item.duration.seconds
            if seconds.isFinite && seconds > 0 && abs(seconds - duration) > 1 {
                duration = seconds
                updateNowPlaying()
            }
        }
        if isPlaying, duration > 0, currentTime > duration + 2 {
            itemEnded()
        }
    }

    private func itemEnded() {
        if repeatMode == .one {
            seek(to: 0)
            resume()
        } else {
            next()
        }
    }

    private func handleInterruption(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        if type == .began {
            isPlaying = false
            updateNowPlaying()
        } else if let optionsRaw = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt,
                  AVAudioSession.InterruptionOptions(rawValue: optionsRaw).contains(.shouldResume) {
            resume()
        }
    }

    private func setupRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            self?.resume()
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            self?.pause()
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            self?.togglePlay()
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            self?.next()
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            self?.previous()
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let positionEvent = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            self?.seek(to: positionEvent.positionTime)
            return .success
        }
    }

    private func updateNowPlaying() {
        guard let song = current else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: song.title,
            MPMediaItemPropertyArtist: song.artist,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
        ]
        if let cached = cachedArtwork, cached.id == song.id {
            info[MPMediaItemPropertyArtwork] = cached.artwork
        } else if let image = ArtworkCache.shared.image(for: song) {
            let artwork = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
            cachedArtwork = (id: song.id, artwork: artwork)
            info[MPMediaItemPropertyArtwork] = artwork
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}
