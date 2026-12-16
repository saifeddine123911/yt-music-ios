import SwiftUI
import UniformTypeIdentifiers

struct RootView: View {
    @State private var showSplash = true
    @State private var revealed = false

    var body: some View {
        ZStack {
            ContentView(revealed: revealed)
            if showSplash {
                SplashView {
                    withAnimation(.easeInOut(duration: 0.6)) {
                        showSplash = false
                    }
                    revealed = true
                }
                .transition(.opacity.combined(with: .scale(scale: 1.25)))
                .zIndex(1)
            }
        }
        .preferredColorScheme(.dark)
    }
}

struct ContentView: View {
    let revealed: Bool

    @EnvironmentObject private var library: Library
    @EnvironmentObject private var player: Player
    @EnvironmentObject private var downloader: Downloader
    @Environment(\.scenePhase) private var scenePhase
    @Namespace private var playerSpace
    @FocusState private var linkFocused: Bool
    @State private var link = ""
    @State private var search = ""
    @State private var message: String?
    @State private var showImporter = false
    @State private var expanded = false
    @State private var editing: Song?

    private var filteredSongs: [Song] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return library.songs }
        return library.songs.filter {
            $0.title.localizedCaseInsensitiveContains(query) || $0.artist.localizedCaseInsensitiveContains(query)
        }
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        if hour < 12 {
            return "Good morning"
        }
        if hour < 18 {
            return "Good afternoon"
        }
        return "Good evening"
    }

    private var linkIsEmpty: Bool {
        link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var alertBinding: Binding<Bool> {
        Binding(
            get: { message != nil },
            set: { shown in
                if !shown {
                    message = nil
                }
            }
        )
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            BrandBackdrop(animated: !expanded)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    header
                        .reveal(revealed, delay: 0)
                    addCard
                        .reveal(revealed, delay: 0.08)
                    if !downloader.jobs.isEmpty {
                        downloadsSection
                    }
                    songsHeader
                        .reveal(revealed, delay: 0.16)
                    if library.songs.isEmpty {
                        emptyState
                            .reveal(revealed, delay: 0.24)
                    } else {
                        ForEach(Array(filteredSongs.enumerated()), id: \.element.id) { index, song in
                            songRow(song)
                                .reveal(revealed, delay: 0.2 + min(Double(index), 10) * 0.05)
                                .scrollTransition(.interactive, axis: .vertical) { content, phase in
                                    content
                                        .opacity(phase.isIdentity ? 1 : 0.35)
                                        .scaleEffect(phase.isIdentity ? 1 : 0.92)
                                }
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, player.current == nil ? 40 : 130)
                .animation(.spring(response: 0.45, dampingFraction: 0.85), value: downloader.jobs.count)
                .animation(.spring(response: 0.45, dampingFraction: 0.85), value: library.songs.count)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollIndicators(.hidden)

            if player.current != nil && !expanded {
                MiniPlayer(namespace: playerSpace) {
                    openPlayer()
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 6)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(1)
            }

            if expanded && player.current != nil {
                NowPlayingView(namespace: playerSpace) {
                    closePlayer()
                }
                .transition(.asymmetric(insertion: .opacity, removal: .opacity))
                .zIndex(2)
            }
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.85), value: player.current == nil)
        .sheet(item: $editing) { song in
            EditSongView(song: song)
                .environmentObject(library)
                .environmentObject(player)
                .presentationDetents([.medium])
                .presentationBackground(Brand.deep)
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.audio, .mpeg4Movie], allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result else { return }
            Task {
                let count = await library.importFiles(urls)
                message = count == 0 ? "No songs were imported." : "\(count) song(s) imported."
            }
        }
        .alert(message ?? "", isPresented: alertBinding) {
            Button("OK", role: .cancel) {}
        }
        .onOpenURL { url in
            handleOpenURL(url)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                library.reload()
            }
        }
        .onChange(of: player.current == nil) { _, isEmpty in
            if isEmpty {
                expanded = false
            }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            ZStack {
                PulseRings(active: player.isPlaying, spread: 0.7)
                    .frame(width: 50, height: 50)
                WaveLogo(size: 50, animated: player.isPlaying)
                    .shadow(color: Color.black.opacity(0.2), radius: 8, x: 0, y: 4)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("MY MUSIC")
                    .font(.system(size: 26, weight: .heavy))
                    .fontWidth(.expanded)
                    .foregroundStyle(.white)
                Text(greeting)
                    .font(.footnote.weight(.medium))
                    .tracking(1.5)
                    .foregroundStyle(.white.opacity(0.75))
            }
            Spacer()
            Menu {
                Button {
                    player.playAll(library.songs, shuffled: false)
                } label: {
                    Label("Play all", systemImage: "play.fill")
                }
                Button {
                    player.playAll(library.songs, shuffled: true)
                } label: {
                    Label("Shuffle all", systemImage: "shuffle")
                }
                Divider()
                Button {
                    showImporter = true
                } label: {
                    Label("Import from Files", systemImage: "folder")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background(Color.white.opacity(0.15), in: Circle())
                    .overlay(Circle().stroke(Color.white.opacity(0.2), lineWidth: 1))
            }
        }
        .padding(.top, 6)
        .padding(.bottom, 4)
    }

    private var addCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Add from YouTube", systemImage: "sparkles")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white.opacity(0.9))
                .symbolEffect(.pulse, isActive: linkFocused)
            HStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "link")
                        .foregroundStyle(.white.opacity(0.6))
                    TextField("", text: $link, prompt: Text("Paste a YouTube link").foregroundStyle(.white.opacity(0.45)))
                        .focused($linkFocused)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .submitLabel(.go)
                        .foregroundStyle(.white)
                        .tint(.white)
                        .onSubmit {
                            startDownload()
                        }
                    if !link.isEmpty {
                        Button {
                            link = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.white.opacity(0.6))
                        }
                        .transition(.scale.combined(with: .opacity))
                    }
                }
                .padding(.horizontal, 14)
                .frame(height: 48)
                .background(Color.black.opacity(0.2), in: Capsule())
                .overlay(Capsule().stroke(Color.white.opacity(linkFocused ? 0.7 : 0.15), lineWidth: linkFocused ? 1.5 : 1))
                .animation(.easeInOut(duration: 0.2), value: linkFocused)
                .animation(.spring(response: 0.3, dampingFraction: 0.7), value: link.isEmpty)
                PasteButton(payloadType: String.self) { strings in
                    Task { @MainActor in
                        guard let first = strings.first else { return }
                        link = first
                        startDownload()
                    }
                }
                .labelStyle(.iconOnly)
                .buttonBorderShape(.circle)
                .tint(Color.white.opacity(0.25))
            }
            Button {
                startDownload()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.down.circle.fill")
                    Text("Download")
                        .fontWeight(.bold)
                }
                .font(.headline)
                .foregroundStyle(Brand.red)
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(Color.white, in: Capsule())
                .shadow(color: Color.black.opacity(0.25), radius: 12, x: 0, y: 6)
            }
            .buttonStyle(PressableStyle(scale: 0.95))
            .disabled(linkIsEmpty)
            .opacity(linkIsEmpty ? 0.6 : 1)
            .animation(.easeInOut(duration: 0.2), value: linkIsEmpty)
        }
        .padding(16)
        .glassCard()
    }

    private var downloadsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("DOWNLOADS")
                    .font(.caption.weight(.bold))
                    .tracking(2)
                    .foregroundStyle(.white.opacity(0.75))
                Spacer()
                if downloader.jobs.contains(where: { $0.isFinished }) {
                    Button("Clear") {
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                            downloader.clearFinished()
                        }
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                }
            }
            ForEach(downloader.jobs) { job in
                JobCard(job: job)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if job.isFailed {
                            downloader.retry(job.id)
                        }
                    }
                    .transition(.asymmetric(
                        insertion: .move(edge: .top).combined(with: .opacity),
                        removal: .scale(scale: 0.8).combined(with: .opacity)
                    ))
            }
        }
        .padding(.top, 4)
    }

    private var songsHeader: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("YOUR SONGS")
                        .font(.caption.weight(.bold))
                        .tracking(2)
                        .foregroundStyle(.white.opacity(0.75))
                    Text(library.songs.count == 1 ? "1 song" : "\(library.songs.count) songs")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white)
                        .contentTransition(.numericText())
                }
                Spacer()
                if !library.songs.isEmpty {
                    Button {
                        player.playAll(library.songs, shuffled: false)
                    } label: {
                        Image(systemName: "play.fill")
                            .font(.headline)
                            .foregroundStyle(Brand.red)
                            .frame(width: 44, height: 44)
                            .background(Color.white, in: Circle())
                    }
                    .buttonStyle(PressableStyle())
                    Button {
                        player.playAll(library.songs, shuffled: true)
                    } label: {
                        Image(systemName: "shuffle")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .background(Color.white.opacity(0.18), in: Circle())
                    }
                    .buttonStyle(PressableStyle())
                }
            }
            if !library.songs.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.white.opacity(0.6))
                    TextField("", text: $search, prompt: Text("Search your songs").foregroundStyle(.white.opacity(0.45)))
                        .foregroundStyle(.white)
                        .tint(.white)
                        .autocorrectionDisabled()
                    if !search.isEmpty {
                        Button {
                            search = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.white.opacity(0.6))
                        }
                    }
                }
                .padding(.horizontal, 14)
                .frame(height: 42)
                .background(Color.black.opacity(0.18), in: Capsule())
            }
        }
        .padding(.top, 8)
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            ZStack {
                PulseRings(active: true, spread: 1.0)
                    .frame(width: 110, height: 110)
                WaveLogo(size: 100)
            }
            .padding(.top, 20)
            .padding(.bottom, 10)
            Text("Your music starts here")
                .font(.title3.weight(.bold))
                .foregroundStyle(.white)
            VStack(alignment: .leading, spacing: 10) {
                Label("In YouTube tap Share → Copy link", systemImage: "1.circle.fill")
                Label("Tap the paste button above", systemImage: "2.circle.fill")
                Label("Enjoy it anywhere, even offline", systemImage: "3.circle.fill")
            }
            .font(.subheadline)
            .foregroundStyle(.white.opacity(0.85))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .glassCard()
    }

    private func songRow(_ song: Song) -> some View {
        let isCurrent = player.current?.id == song.id
        return SongRow(song: song, isCurrent: isCurrent, isPlaying: isCurrent && player.isPlaying)
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                    player.play(song, in: filteredSongs)
                }
            }
            .contextMenu {
                Button {
                    player.play(song, in: filteredSongs)
                } label: {
                    Label("Play", systemImage: "play.fill")
                }
                Button {
                    editing = song
                } label: {
                    Label("Edit title and artist", systemImage: "pencil")
                }
                ShareLink(item: Storage.songURL(song)) {
                    Label("Share file", systemImage: "square.and.arrow.up")
                }
                Divider()
                Button(role: .destructive) {
                    delete(song)
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
            .sensoryFeedback(.selection, trigger: isCurrent)
    }

    private func openPlayer() {
        withAnimation(.spring(response: 0.55, dampingFraction: 0.86)) {
            expanded = true
        }
    }

    private func closePlayer() {
        withAnimation(.spring(response: 0.5, dampingFraction: 0.88)) {
            expanded = false
        }
    }

    private func startDownload() {
        let text = link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        linkFocused = false
        if let error = downloader.enqueue(text) {
            message = error
        } else {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                link = ""
            }
        }
    }

    private func delete(_ song: Song) {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
            player.remove(song)
            library.delete(song)
        }
    }

    private func handleOpenURL(_ url: URL) {
        guard url.scheme?.lowercased() == "ytmusicapp" else { return }
        let parts = url.absoluteString.components(separatedBy: "url=")
        guard parts.count > 1 else { return }
        let raw = parts.dropFirst().joined(separator: "url=")
        let shared = raw.removingPercentEncoding ?? raw
        if let error = downloader.enqueue(shared) {
            message = error
        }
    }
}

struct RevealModifier: ViewModifier {
    let visible: Bool
    let delay: Double

    func body(content: Content) -> some View {
        content
            .opacity(visible ? 1 : 0)
            .offset(y: visible ? 0 : 28)
            .animation(.spring(response: 0.6, dampingFraction: 0.8).delay(delay), value: visible)
    }
}

extension View {
    func reveal(_ visible: Bool, delay: Double) -> some View {
        modifier(RevealModifier(visible: visible, delay: delay))
    }
}

struct SongRow: View {
    let song: Song
    let isCurrent: Bool
    let isPlaying: Bool

    var body: some View {
        HStack(spacing: 14) {
            ArtworkView(song: song, size: 56)
                .overlay {
                    if isCurrent {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.black.opacity(0.4))
                            EqualizerBars(active: isPlaying)
                        }
                        .transition(.opacity)
                    }
                }
            VStack(alignment: .leading, spacing: 4) {
                Text(song.title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(song.artist)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.65))
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            if song.duration > 0 {
                Text(formatTime(song.duration))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.white.opacity(0.55))
            }
        }
        .padding(10)
        .glassCard(cornerRadius: 20, highlighted: isCurrent)
        .shadow(color: isCurrent ? Brand.glow.opacity(0.55) : Color.clear, radius: 16, x: 0, y: 6)
        .scaleEffect(isCurrent ? 1.02 : 1)
        .animation(.spring(response: 0.4, dampingFraction: 0.75), value: isCurrent)
    }
}

struct JobCard: View {
    let job: DownloadJob

    private var icon: String {
        switch job.state {
        case .waiting:
            return "clock"
        case .fetching:
            return "magnifyingglass"
        case .downloading:
            return "arrow.down"
        case .finishing:
            return "photo"
        case .done:
            return "checkmark"
        case .failed:
            return "arrow.clockwise"
        }
    }

    private var statusText: String {
        switch job.state {
        case .waiting:
            return "Waiting…"
        case .fetching:
            return "Finding the audio…"
        case .downloading:
            return "Downloading \(Int(job.progress * 100))%"
        case .finishing:
            return "Adding the cover…"
        case .done:
            return "Added to your songs"
        case .failed(let text):
            return text + " Tap to try again."
        }
    }

    private var showsProgress: Bool {
        switch job.state {
        case .fetching, .downloading, .finishing:
            return true
        default:
            return false
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(job.isFailed ? Color.black.opacity(0.3) : Color.white.opacity(job.state == .done ? 1 : 0.15))
                    .frame(width: 44, height: 44)
                Image(systemName: icon)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(job.state == .done ? Brand.red : Color.white)
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.pulse, isActive: showsProgress)
                    .symbolEffect(.bounce, value: job.state == .done)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(job.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(statusText)
                    .font(.caption)
                    .foregroundStyle(job.isFailed ? Color(red: 1, green: 0.85, blue: 0.8) : Color.white.opacity(0.7))
                    .lineLimit(2)
                    .contentTransition(.numericText())
                if showsProgress {
                    LiquidProgress(value: job.state == .fetching ? 0.04 : job.progress)
                        .transition(.opacity)
                }
            }
        }
        .padding(12)
        .glassCard(cornerRadius: 20)
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: job.state)
    }
}

struct ArtworkView: View {
    let song: Song?
    let size: CGFloat
    var corner: CGFloat?

    var body: some View {
        ZStack {
            if let song, let image = ArtworkCache.shared.image(for: song) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                LinearGradient(colors: [Brand.glow, Brand.deep], startPoint: .topLeading, endPoint: .bottomTrailing)
                WaveLogo(size: size * 0.5, animated: false)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: corner ?? size * 0.2, style: .continuous))
    }
}

struct MiniPlayer: View {
    @EnvironmentObject private var player: Player
    let namespace: Namespace.ID
    let onOpen: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            ArtworkView(song: player.current, size: 50, corner: 12)
                .matchedGeometryEffect(id: "artwork", in: namespace)
            VStack(alignment: .leading, spacing: 3) {
                Text(player.current?.title ?? "")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text(player.current?.artist ?? "")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1)
            }
            .id(player.current?.id)
            .transition(.push(from: .trailing))
            Spacer(minLength: 6)
            EqualizerBars(active: player.isPlaying, height: 14)
                .frame(width: 22)
            Button {
                player.togglePlay()
            } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.title2)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 44, height: 44)
            }
            .sensoryFeedback(.impact(weight: .light), trigger: player.isPlaying)
            Button {
                player.next()
            } label: {
                Image(systemName: "forward.fill")
                    .font(.title3)
                    .frame(width: 38, height: 44)
            }
        }
        .buttonStyle(PressableStyle())
        .foregroundStyle(.white)
        .padding(.leading, 8)
        .padding(.trailing, 6)
        .padding(.vertical, 8)
        .background {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.55, green: 0.06, blue: 0.05), Brand.night], startPoint: .topLeading, endPoint: .bottomTrailing))
                .matchedGeometryEffect(id: "background", in: namespace)
                .shadow(color: Color.black.opacity(0.45), radius: 18, x: 0, y: 10)
        }
        .overlay(alignment: .bottom) {
            GeometryReader { geo in
                let fraction = player.duration > 0 ? min(player.currentTime / player.duration, 1) : 0
                Capsule()
                    .fill(Color.white)
                    .frame(width: geo.size.width * CGFloat(fraction), height: 2.5)
                    .shadow(color: Brand.glow, radius: 4)
            }
            .frame(height: 2.5)
            .padding(.horizontal, 18)
            .padding(.bottom, 2)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(0.15), lineWidth: 1)
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: player.current?.id)
        .contentShape(Rectangle())
        .onTapGesture(perform: onOpen)
        .gesture(
            DragGesture(minimumDistance: 20)
                .onEnded { value in
                    if value.translation.height < -30 {
                        onOpen()
                    }
                }
        )
    }
}

struct EditSongView: View {
    @EnvironmentObject private var library: Library
    @EnvironmentObject private var player: Player
    @Environment(\.dismiss) private var dismiss
    let song: Song
    @State private var title = ""
    @State private var artist = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Title", text: $title)
                    TextField("Artist", text: $artist)
                }
                .listRowBackground(Color.white.opacity(0.1))
            }
            .scrollContentBackground(.hidden)
            .navigationTitle("Edit song")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        library.update(song, title: title, artist: artist)
                        if let updated = library.songs.first(where: { $0.id == song.id }) {
                            player.refresh(updated)
                        }
                        dismiss()
                    }
                    .fontWeight(.bold)
                }
            }
            .tint(.white)
            .onAppear {
                title = song.title
                artist = song.artist
            }
        }
    }
}
