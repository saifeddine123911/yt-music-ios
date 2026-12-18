import SwiftUI

struct NowPlayingView: View {
    @EnvironmentObject private var player: Player
    @EnvironmentObject private var library: Library
    let namespace: Namespace.ID
    let onClose: () -> Void

    @State private var scrub: Double?
    @State private var dragOffset: CGFloat = 0
    @State private var showControls = false
    @State private var previousTaps = 0
    @State private var nextTaps = 0
    @State private var addedTaps = 0

    private var shownTime: Double {
        scrub ?? player.currentTime
    }

    private var isFavorite: Bool {
        guard let song = player.current else { return false }
        return library.isFavorite(song)
    }

    var body: some View {
        ZStack {
            backgroundLayer
            GeometryReader { geo in
                content(width: geo.size.width)
            }
        }
        .offset(y: dragOffset)
        .gesture(
            DragGesture(minimumDistance: 15)
                .onChanged { value in
                    dragOffset = max(0, value.translation.height)
                }
                .onEnded { value in
                    if value.translation.height > 140 || value.predictedEndTranslation.height > 360 {
                        onClose()
                    } else {
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                            dragOffset = 0
                        }
                    }
                }
        )
        .onAppear {
            withAnimation(.easeOut(duration: 0.4).delay(0.12)) {
                showControls = true
            }
        }
    }

    private var backgroundLayer: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 36, style: .continuous)
                .fill(Brand.playerBackground)
                .matchedGeometryEffect(id: "background", in: namespace)
            if let song = player.current, let image = ArtworkCache.shared.image(for: song) {
                Color.clear
                    .overlay {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .blur(radius: 60)
                            .opacity(0.35)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 36, style: .continuous))
                    .transition(.opacity)
                    .id(song.id)
                    .opacity(showControls ? 1 : 0)
            }
            GeometryReader { geo in
                GlassSphere(size: geo.size.width * 1.15, animated: player.isPlaying)
                    .position(x: geo.size.width / 2, y: geo.size.height + geo.size.width * 0.18)
                    .opacity(showControls ? 0.75 : 0)
            }
            .clipShape(RoundedRectangle(cornerRadius: 36, style: .continuous))
            .allowsHitTesting(false)
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.6), value: player.current?.id)
    }

    private func content(width: CGFloat) -> some View {
        let artSize = min(width - 64, 330)
        return VStack(spacing: 0) {
            HStack {
                Button {
                    onClose()
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.headline.weight(.bold))
                        .frame(width: 42, height: 42)
                        .background(Color.white.opacity(0.15), in: Circle())
                }
                Spacer()
                VStack(spacing: 2) {
                    Text("NOW PLAYING")
                        .font(.caption2.weight(.bold))
                        .tracking(3)
                        .foregroundStyle(.white.opacity(0.7))
                    Text("MY MUSIC")
                        .font(.caption.weight(.heavy))
                        .fontWidth(.expanded)
                }
                Spacer()
                WaveLogo(size: 34, animated: player.isPlaying)
                    .frame(width: 42, height: 42)
            }
            .opacity(showControls ? 1 : 0)
            .padding(.top, 8)

            Spacer(minLength: 16)

            ZStack {
                PulseRings(active: player.isPlaying, spread: 0.35)
                    .frame(width: artSize, height: artSize)
                ArtworkView(song: player.current, size: artSize, corner: 30)
                    .matchedGeometryEffect(id: "artwork", in: namespace)
                    .shadow(color: Brand.glow.opacity(player.isPlaying ? 0.7 : 0.3), radius: 34, x: 0, y: 16)
                    .scaleEffect(player.isPlaying ? 1 : 0.84)
                    .animation(.spring(response: 0.55, dampingFraction: 0.62), value: player.isPlaying)
            }

            Spacer(minLength: 16)

            VStack(spacing: 18) {
                HStack(spacing: 10) {
                    playlistMenu
                    VStack(spacing: 6) {
                        Text(player.current?.title ?? "")
                            .font(.title2.weight(.bold))
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                        Text(player.current?.artist ?? "")
                            .font(.body.weight(.medium))
                            .foregroundStyle(.white.opacity(0.7))
                            .lineLimit(1)
                    }
                    .id(player.current?.id)
                    .transition(.asymmetric(
                        insertion: .push(from: .trailing),
                        removal: .push(from: .leading)
                    ))
                    .frame(maxWidth: .infinity)
                    favoriteButton
                }

                WaveVisualizer(active: player.isPlaying)

                VStack(spacing: 2) {
                    SeekBar(
                        value: player.currentTime,
                        total: max(player.duration, 1),
                        scrub: $scrub,
                        onStart: { player.beginScrubbing() },
                        onEnd: { seconds in player.endScrubbing(at: seconds) }
                    )
                    HStack {
                        Text(formatTime(shownTime))
                        Spacer()
                        Text("-" + formatTime(max(0, player.duration - shownTime)))
                    }
                    .font(.caption.monospacedDigit().weight(.medium))
                    .foregroundStyle(.white.opacity(0.7))
                }

                controls
            }
            .opacity(showControls ? 1 : 0)
            .offset(y: showControls ? 0 : 40)

            Spacer(minLength: 20)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 26)
        .animation(.spring(response: 0.5, dampingFraction: 0.85), value: player.current?.id)
    }

    private var favoriteButton: some View {
        Button {
            guard let song = player.current else { return }
            withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) {
                library.toggleFavorite(song)
            }
        } label: {
            Image(systemName: isFavorite ? "heart.fill" : "heart")
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.bounce, value: isFavorite)
                .frame(width: 44, height: 44)
                .background(Color.white.opacity(isFavorite ? 0.28 : 0.12), in: Circle())
                .shadow(color: isFavorite ? Brand.glow.opacity(0.8) : Color.clear, radius: 10)
        }
        .buttonStyle(PressableStyle())
        .sensoryFeedback(.impact(weight: .light), trigger: isFavorite)
    }

    private var playlistMenu: some View {
        Menu {
            if let song = player.current {
                ForEach(library.playlists) { playlist in
                    Button {
                        if library.contains(song, inPlaylist: playlist.id) {
                            library.remove(song, fromPlaylist: playlist.id)
                        } else {
                            library.add(song, toPlaylist: playlist.id)
                            addedTaps += 1
                        }
                    } label: {
                        if library.contains(song, inPlaylist: playlist.id) {
                            Label(playlist.name, systemImage: "checkmark")
                        } else {
                            Text(playlist.name)
                        }
                    }
                }
                if !library.playlists.isEmpty {
                    Divider()
                }
                Button {
                    library.createPlaylist(named: "", with: [song.id])
                    addedTaps += 1
                } label: {
                    Label("New playlist with this song", systemImage: "plus")
                }
            }
        } label: {
            Image(systemName: "text.badge.plus")
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)
                .symbolEffect(.bounce, value: addedTaps)
                .frame(width: 44, height: 44)
                .background(Color.white.opacity(0.12), in: Circle())
        }
        .tint(.white)
        .sensoryFeedback(.success, trigger: addedTaps)
    }

    private var controls: some View {
        HStack {
            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                    player.toggleShuffle()
                }
            } label: {
                Image(systemName: "shuffle")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(player.shuffle ? Color.white : Color.white.opacity(0.45))
                    .frame(width: 44, height: 44)
                    .background(Color.white.opacity(player.shuffle ? 0.18 : 0), in: Circle())
            }
            .sensoryFeedback(.selection, trigger: player.shuffle)

            Spacer()

            Button {
                previousTaps += 1
                player.previous()
            } label: {
                Image(systemName: "backward.fill")
                    .font(.system(size: 30))
                    .symbolEffect(.bounce, value: previousTaps)
                    .frame(width: 56, height: 56)
            }

            Spacer()

            Button {
                player.togglePlay()
            } label: {
                ZStack {
                    Circle()
                        .fill(Color.white)
                        .frame(width: 80, height: 80)
                        .shadow(color: Brand.glow.opacity(0.9), radius: player.isPlaying ? 26 : 10)
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 32, weight: .bold))
                        .foregroundStyle(Brand.red)
                        .contentTransition(.symbolEffect(.replace))
                        .offset(x: player.isPlaying ? 0 : 3)
                }
            }
            .sensoryFeedback(.impact(weight: .medium), trigger: player.isPlaying)

            Spacer()

            Button {
                nextTaps += 1
                player.next()
            } label: {
                Image(systemName: "forward.fill")
                    .font(.system(size: 30))
                    .symbolEffect(.bounce, value: nextTaps)
                    .frame(width: 56, height: 56)
            }

            Spacer()

            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                    player.cycleRepeat()
                }
            } label: {
                Image(systemName: player.repeatMode == .one ? "repeat.1" : "repeat")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(player.repeatMode == .off ? Color.white.opacity(0.45) : Color.white)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 44, height: 44)
                    .background(Color.white.opacity(player.repeatMode == .off ? 0 : 0.18), in: Circle())
            }
            .sensoryFeedback(.selection, trigger: player.repeatMode)
        }
        .buttonStyle(PressableStyle())
    }
}
