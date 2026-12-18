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

enum LibraryTab: String, CaseIterable, Identifiable {
    case songs
    case favorites
    case playlists

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .songs:
            return "Songs"
        case .favorites:
            return "Favorites"
        case .playlists:
            return "Playlists"
        }
    }

    var icon: String {
        switch self {
        case .songs:
            return "music.note"
        case .favorites:
            return "heart.fill"
        case .playlists:
            return "music.note.list"
        }
    }
}

struct ContentView: View {
    let revealed: Bool

    @EnvironmentObject private var library: Library
    @EnvironmentObject private var player: Player
    @EnvironmentObject private var downloader: Downloader
    @Environment(\.scenePhase) private var scenePhase
    @Namespace private var playerSpace
    @Namespace private var tabSpace
    @FocusState private var linkFocused: Bool
    @StateObject private var searchModel = YouTubeSearchModel()
    @State private var link = ""
    @State private var search = ""
    @State private var message: String?
    @State private var showImporter = false
    @State private var expanded = false
    @State private var editing: Song?
    @State private var tab: LibraryTab = .songs
    @State private var openPlaylistID: String?
    @State private var showSearch = false
    @State private var showNewPlaylist = false
    @State private var newPlaylistName = ""
    @State private var songForNewPlaylist: Song?
    @State private var renaming: Playlist?
    @State private var renameText = ""
    @State private var deleting: Playlist?
    @State private var picking: Playlist?
    @State private var reordering: Playlist?
    @State private var toast: String?
    @State private var toastToken = 0

    private var openPlaylist: Playlist? {
        guard let openPlaylistID else { return nil }
        return library.playlist(id: openPlaylistID)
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

    private var renameBinding: Binding<Bool> {
        Binding(
            get: { renaming != nil },
            set: { shown in
                if !shown {
                    renaming = nil
                }
            }
        )
    }

    private var deleteBinding: Binding<Bool> {
        Binding(
            get: { deleting != nil },
            set: { shown in
                if !shown {
                    deleting = nil
                }
            }
        )
    }

    private func filtered(_ list: [Song]) -> [Song] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return list }
        return list.filter {
            $0.title.localizedCaseInsensitiveContains(query) || $0.artist.localizedCaseInsensitiveContains(query)
        }
    }

    private func countText(_ count: Int) -> String {
        count == 1 ? "1 song" : "\(count) songs"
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
                    tabBar
                        .reveal(revealed, delay: 0.12)
                    sectionContent
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, player.current == nil ? 40 : 130)
                .animation(.spring(response: 0.45, dampingFraction: 0.85), value: downloader.jobs.count)
                .animation(.spring(response: 0.45, dampingFraction: 0.85), value: library.songs.count)
                .animation(.spring(response: 0.45, dampingFraction: 0.85), value: library.favoriteIDs)
                .animation(.spring(response: 0.45, dampingFraction: 0.85), value: library.playlists)
                .confirmationDialog("Delete this playlist?", isPresented: deleteBinding, titleVisibility: .visible, presenting: deleting) { playlist in
                    Button("Delete \"\(playlist.name)\"", role: .destructive) {
                        withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) {
                            if openPlaylistID == playlist.id {
                                openPlaylistID = nil
                            }
                            library.deletePlaylist(playlist.id)
                        }
                        deleting = nil
                    }
                    Button("Cancel", role: .cancel) {
                        deleting = nil
                    }
                } message: { _ in
                    Text("Your songs stay in your library.")
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollIndicators(.hidden)
            .alert("New playlist", isPresented: $showNewPlaylist) {
                TextField("Playlist name", text: $newPlaylistName)
                Button("Create") {
                    createPlaylist()
                }
                Button("Cancel", role: .cancel) {
                    songForNewPlaylist = nil
                }
            } message: {
                Text(songForNewPlaylist == nil ? "Give your playlist a name." : "The song will be added to it.")
            }

            if let toast {
                Label(toast, systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Brand.red)
                    .lineLimit(1)
                    .padding(.horizontal, 18)
                    .frame(height: 44)
                    .background(Color.white, in: Capsule())
                    .shadow(color: Color.black.opacity(0.3), radius: 14, x: 0, y: 8)
                    .padding(.horizontal, 24)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .padding(.top, 6)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(3)
            }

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
        .sheet(isPresented: $showSearch) {
            YouTubeSearchView(model: searchModel)
                .environmentObject(library)
                .environmentObject(player)
                .environmentObject(downloader)
                .presentationDragIndicator(.visible)
                .presentationBackground(Brand.deep)
        }
        .sheet(item: $picking) { playlist in
            PlaylistSongPicker(playlistID: playlist.id)
                .environmentObject(library)
                .presentationBackground(Brand.deep)
        }
        .sheet(item: $reordering) { playlist in
            PlaylistReorderView(playlistID: playlist.id)
                .environmentObject(library)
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
            Button {
                showSearch = true
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background(Color.white.opacity(0.15), in: Circle())
                    .overlay(Circle().stroke(Color.white.opacity(0.2), lineWidth: 1))
            }
            .buttonStyle(PressableStyle())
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
                    askNewPlaylist(for: nil)
                } label: {
                    Label("New playlist", systemImage: "music.note.list")
                }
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
            Button {
                linkFocused = false
                showSearch = true
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .font(.headline.weight(.bold))
                    Text("Search songs on YouTube")
                        .fontWeight(.bold)
                    Spacer()
                    Image(systemName: "arrow.up.right")
                        .font(.subheadline.weight(.bold))
                        .opacity(0.7)
                }
                .font(.headline)
                .foregroundStyle(Brand.red)
                .padding(.horizontal, 18)
                .frame(height: 52)
                .background(Color.white, in: Capsule())
                .shadow(color: Color.black.opacity(0.25), radius: 12, x: 0, y: 6)
            }
            .buttonStyle(PressableStyle(scale: 0.96))
            HStack(spacing: 10) {
                Rectangle()
                    .fill(Color.white.opacity(0.2))
                    .frame(height: 1)
                Text("or paste a link")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.65))
                    .fixedSize()
                Rectangle()
                    .fill(Color.white.opacity(0.2))
                    .frame(height: 1)
            }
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
            if !linkIsEmpty {
                Button {
                    startDownload()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.down.circle.fill")
                        Text("Download")
                            .fontWeight(.bold)
                    }
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(Color.white.opacity(0.22), in: Capsule())
                    .overlay(Capsule().stroke(Color.white.opacity(0.35), lineWidth: 1))
                }
                .buttonStyle(PressableStyle(scale: 0.95))
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .padding(16)
        .glassCard()
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: linkIsEmpty)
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

    private var tabBar: some View {
        HStack(spacing: 4) {
            ForEach(LibraryTab.allCases) { item in
                let selected = tab == item
                Button {
                    selectTab(item)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: item.icon)
                            .symbolEffect(.bounce, value: selected)
                        Text(item.title)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(selected ? Brand.red : Color.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                    .background {
                        if selected {
                            Capsule()
                                .fill(Color.white)
                                .matchedGeometryEffect(id: "tab", in: tabSpace)
                                .shadow(color: Color.black.opacity(0.2), radius: 8, x: 0, y: 4)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(PressableStyle(scale: 0.94))
            }
        }
        .padding(5)
        .background(Color.black.opacity(0.2), in: Capsule())
        .overlay(Capsule().stroke(Color.white.opacity(0.12), lineWidth: 1))
        .sensoryFeedback(.selection, trigger: tab)
        .padding(.top, 6)
    }

    @ViewBuilder
    private var sectionContent: some View {
        switch tab {
        case .songs:
            let shown = filtered(library.songs)
            listHeader(title: "YOUR SONGS", list: library.songs)
                .reveal(revealed, delay: 0.16)
            if library.songs.isEmpty {
                emptyState
                    .reveal(revealed, delay: 0.24)
            } else {
                rows(shown, playlist: nil)
                if shown.isEmpty {
                    noMatches
                }
            }
        case .favorites:
            let favorites = library.favoriteSongs
            let shown = filtered(favorites)
            listHeader(title: "FAVORITES", list: favorites)
            if favorites.isEmpty {
                favoritesEmpty
                    .transition(.scale(scale: 0.95).combined(with: .opacity))
            } else {
                rows(shown, playlist: nil)
                if shown.isEmpty {
                    noMatches
                }
            }
        case .playlists:
            if let playlist = openPlaylist {
                let list = library.songs(in: playlist)
                playlistHeader(playlist, list: list)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                if list.isEmpty {
                    playlistEmpty(playlist)
                        .transition(.opacity)
                } else {
                    rows(list, playlist: playlist)
                }
            } else {
                playlistsSection
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }
        }
    }

    private func listHeader(title: String, list: [Song]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.caption.weight(.bold))
                        .tracking(2)
                        .foregroundStyle(.white.opacity(0.75))
                    Text(countText(list.count))
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white)
                        .contentTransition(.numericText())
                }
                Spacer()
                if !list.isEmpty {
                    Button {
                        player.playAll(list, shuffled: false)
                    } label: {
                        Image(systemName: "play.fill")
                            .font(.headline)
                            .foregroundStyle(Brand.red)
                            .frame(width: 44, height: 44)
                            .background(Color.white, in: Circle())
                    }
                    .buttonStyle(PressableStyle())
                    Button {
                        player.playAll(list, shuffled: true)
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
            if !list.isEmpty {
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
        .padding(.top, 4)
    }

    private var noMatches: some View {
        Text("No songs match \"\(search)\"")
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.white.opacity(0.75))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 20)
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
                Label("Tap Search songs on YouTube", systemImage: "1.circle.fill")
                Label("Tap a song to download it", systemImage: "2.circle.fill")
                Label("Enjoy it anywhere, even offline", systemImage: "3.circle.fill")
            }
            .font(.subheadline)
            .foregroundStyle(.white.opacity(0.85))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .glassCard()
    }

    private var favoritesEmpty: some View {
        VStack(spacing: 14) {
            ZStack {
                PulseRings(active: true, spread: 0.8)
                    .frame(width: 80, height: 80)
                Image(systemName: "heart.fill")
                    .font(.system(size: 38, weight: .bold))
                    .symbolEffect(.pulse)
            }
            .padding(.top, 10)
            Text("No favorites yet")
                .font(.title3.weight(.bold))
            Text("Tap the heart next to any song to add it here.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.8))
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .padding(24)
        .glassCard()
    }

    private var playlistsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("PLAYLISTS")
                        .font(.caption.weight(.bold))
                        .tracking(2)
                        .foregroundStyle(.white.opacity(0.75))
                    Text(library.playlists.count == 1 ? "1 playlist" : "\(library.playlists.count) playlists")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white)
                        .contentTransition(.numericText())
                }
                Spacer()
                Button {
                    askNewPlaylist(for: nil)
                } label: {
                    Image(systemName: "plus")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(Brand.red)
                        .frame(width: 44, height: 44)
                        .background(Color.white, in: Circle())
                }
                .buttonStyle(PressableStyle())
            }
            if library.playlists.isEmpty {
                VStack(spacing: 14) {
                    ZStack {
                        PulseRings(active: true, spread: 0.8)
                            .frame(width: 80, height: 80)
                        Image(systemName: "music.note.list")
                            .font(.system(size: 34, weight: .bold))
                    }
                    .padding(.top, 10)
                    Text("No playlists yet")
                        .font(.title3.weight(.bold))
                    Text("Make playlists for the gym, the car or sleep.")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.8))
                        .multilineTextAlignment(.center)
                    Button {
                        askNewPlaylist(for: nil)
                    } label: {
                        Label("New playlist", systemImage: "plus")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Brand.red)
                            .padding(.horizontal, 20)
                            .frame(height: 44)
                            .background(Color.white, in: Capsule())
                    }
                    .buttonStyle(PressableStyle())
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(24)
                .glassCard()
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                    ForEach(library.playlists) { playlist in
                        let songs = library.songs(in: playlist)
                        let playingHere = player.isPlaying && songs.contains { $0.id == player.current?.id }
                        PlaylistCard(playlist: playlist, songs: songs, isPlaying: playingHere)
                            .onTapGesture {
                                open(playlist)
                            }
                            .contextMenu {
                                Button {
                                    player.playAll(songs, shuffled: false)
                                } label: {
                                    Label("Play", systemImage: "play.fill")
                                }
                                .disabled(songs.isEmpty)
                                Button {
                                    player.playAll(songs, shuffled: true)
                                } label: {
                                    Label("Shuffle", systemImage: "shuffle")
                                }
                                .disabled(songs.isEmpty)
                                Button {
                                    picking = playlist
                                } label: {
                                    Label("Add songs", systemImage: "plus")
                                }
                                Button {
                                    startRename(playlist)
                                } label: {
                                    Label("Rename", systemImage: "pencil")
                                }
                                Divider()
                                Button(role: .destructive) {
                                    deleting = playlist
                                } label: {
                                    Label("Delete playlist", systemImage: "trash")
                                }
                            }
                            .transition(.scale(scale: 0.85).combined(with: .opacity))
                    }
                }
            }
        }
        .padding(.top, 4)
        .alert("Rename playlist", isPresented: renameBinding) {
            TextField("Playlist name", text: $renameText)
            Button("Save") {
                if let renaming {
                    library.renamePlaylist(renaming.id, to: renameText)
                }
                renaming = nil
            }
            Button("Cancel", role: .cancel) {
                renaming = nil
            }
        }
    }

    private func playlistHeader(_ playlist: Playlist, list: [Song]) -> some View {
        let total = list.reduce(0.0) { $0 + $1.duration }
        let summary = total > 0 ? "\(countText(list.count)) · \(formatLongTime(total))" : countText(list.count)
        return VStack(alignment: .leading, spacing: 16) {
            HStack {
                Button {
                    closePlaylist()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.left")
                        Text("Playlists")
                    }
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .frame(height: 38)
                    .background(Color.white.opacity(0.15), in: Capsule())
                }
                .buttonStyle(PressableStyle())
                Spacer()
                Menu {
                    Button {
                        picking = playlist
                    } label: {
                        Label("Add songs", systemImage: "plus")
                    }
                    Button {
                        reordering = playlist
                    } label: {
                        Label("Change order", systemImage: "arrow.up.arrow.down")
                    }
                    .disabled(list.count < 2)
                    Button {
                        startRename(playlist)
                    } label: {
                        Label("Rename", systemImage: "pencil")
                    }
                    Divider()
                    Button(role: .destructive) {
                        deleting = playlist
                    } label: {
                        Label("Delete playlist", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 38, height: 38)
                        .background(Color.white.opacity(0.15), in: Circle())
                }
            }
            HStack(alignment: .center, spacing: 16) {
                PlaylistCover(songs: Array(list.prefix(4)), corner: 22)
                    .frame(width: 124, height: 124)
                    .shadow(color: Color.black.opacity(0.35), radius: 16, x: 0, y: 8)
                VStack(alignment: .leading, spacing: 6) {
                    Text("PLAYLIST")
                        .font(.caption2.weight(.bold))
                        .tracking(2)
                        .foregroundStyle(.white.opacity(0.7))
                    Text(playlist.name)
                        .font(.title2.weight(.heavy))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                    Text(summary)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.white.opacity(0.75))
                        .contentTransition(.numericText())
                }
            }
            HStack(spacing: 10) {
                Button {
                    player.playAll(list, shuffled: false)
                } label: {
                    Label("Play", systemImage: "play.fill")
                        .font(.headline)
                        .foregroundStyle(Brand.red)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(Color.white, in: Capsule())
                        .shadow(color: Color.black.opacity(0.25), radius: 10, x: 0, y: 5)
                }
                .buttonStyle(PressableStyle(scale: 0.95))
                .disabled(list.isEmpty)
                .opacity(list.isEmpty ? 0.6 : 1)
                Button {
                    player.playAll(list, shuffled: true)
                } label: {
                    Label("Shuffle", systemImage: "shuffle")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(Color.white.opacity(0.18), in: Capsule())
                }
                .buttonStyle(PressableStyle(scale: 0.95))
                .disabled(list.isEmpty)
                .opacity(list.isEmpty ? 0.6 : 1)
                Button {
                    picking = playlist
                } label: {
                    Image(systemName: "plus")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 48, height: 48)
                        .background(Color.white.opacity(0.18), in: Circle())
                }
                .buttonStyle(PressableStyle())
            }
        }
        .padding(.top, 4)
        .alert("Rename playlist", isPresented: renameBinding) {
            TextField("Playlist name", text: $renameText)
            Button("Save") {
                if let renaming {
                    library.renamePlaylist(renaming.id, to: renameText)
                }
                renaming = nil
            }
            Button("Cancel", role: .cancel) {
                renaming = nil
            }
        }
    }

    private func playlistEmpty(_ playlist: Playlist) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "music.note.list")
                .font(.system(size: 36, weight: .bold))
                .symbolEffect(.pulse)
            Text("This playlist is empty")
                .font(.headline)
            Button {
                picking = playlist
            } label: {
                Label("Add songs", systemImage: "plus")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Brand.red)
                    .padding(.horizontal, 20)
                    .frame(height: 44)
                    .background(Color.white, in: Capsule())
            }
            .buttonStyle(PressableStyle())
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .padding(24)
        .glassCard()
    }

    private func rows(_ list: [Song], playlist: Playlist?) -> some View {
        ForEach(Array(list.enumerated()), id: \.element.id) { index, song in
            songRow(song, in: list, playlist: playlist)
                .reveal(revealed, delay: 0.2 + min(Double(index), 10) * 0.05)
                .scrollTransition(.interactive, axis: .vertical) { content, phase in
                    content
                        .opacity(phase.isIdentity ? 1 : 0.35)
                        .scaleEffect(phase.isIdentity ? 1 : 0.92)
                }
                .transition(.asymmetric(
                    insertion: .opacity.combined(with: .scale(scale: 0.96)),
                    removal: .opacity.combined(with: .move(edge: .leading))
                ))
        }
    }

    private func songRow(_ song: Song, in list: [Song], playlist: Playlist?) -> some View {
        let isCurrent = player.current?.id == song.id
        let isFavorite = library.isFavorite(song)
        return SongRow(song: song, isCurrent: isCurrent, isPlaying: isCurrent && player.isPlaying, isFavorite: isFavorite) {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                library.toggleFavorite(song)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                player.play(song, in: list)
            }
        }
        .contextMenu {
            Button {
                player.play(song, in: list)
            } label: {
                Label("Play", systemImage: "play.fill")
            }
            Button {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                    library.toggleFavorite(song)
                }
            } label: {
                Label(isFavorite ? "Remove from Favorites" : "Add to Favorites", systemImage: isFavorite ? "heart.slash" : "heart")
            }
            Menu {
                ForEach(library.playlists) { item in
                    let added = item.songIDs.contains(song.id)
                    Button {
                        addToPlaylist(song, item)
                    } label: {
                        Label(item.name, systemImage: added ? "checkmark" : "music.note.list")
                    }
                    .disabled(added)
                }
                if !library.playlists.isEmpty {
                    Divider()
                }
                Button {
                    askNewPlaylist(for: song)
                } label: {
                    Label("New playlist…", systemImage: "plus")
                }
            } label: {
                Label("Add to playlist", systemImage: "text.badge.plus")
            }
            if let playlist {
                Button(role: .destructive) {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                        library.remove(song, fromPlaylist: playlist.id)
                    }
                } label: {
                    Label("Remove from this playlist", systemImage: "minus.circle")
                }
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
                Label("Delete from My Music", systemImage: "trash")
            }
        }
        .sensoryFeedback(.selection, trigger: isCurrent)
    }

    private func selectTab(_ item: LibraryTab) {
        withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) {
            if tab == item {
                openPlaylistID = nil
            } else {
                tab = item
            }
        }
    }

    private func open(_ playlist: Playlist) {
        withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) {
            openPlaylistID = playlist.id
        }
    }

    private func closePlaylist() {
        withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) {
            openPlaylistID = nil
        }
    }

    private func askNewPlaylist(for song: Song?) {
        songForNewPlaylist = song
        newPlaylistName = ""
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            showNewPlaylist = true
        }
    }

    private func createPlaylist() {
        let song = songForNewPlaylist
        let playlist = library.createPlaylist(named: newPlaylistName, with: song.map { [$0.id] } ?? [])
        songForNewPlaylist = nil
        newPlaylistName = ""
        if song != nil {
            showToast("Added to \(playlist.name)")
            return
        }
        withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) {
            tab = .playlists
            openPlaylistID = playlist.id
        }
        if !library.songs.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                picking = playlist
            }
        }
    }

    private func startRename(_ playlist: Playlist) {
        renameText = playlist.name
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            renaming = playlist
        }
    }

    private func addToPlaylist(_ song: Song, _ playlist: Playlist) {
        library.add(song, toPlaylist: playlist.id)
        showToast("Added to \(playlist.name)")
    }

    private func showToast(_ text: String) {
        toastToken += 1
        let token = toastToken
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
            toast = text
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
            guard token == toastToken else { return }
            withAnimation(.easeInOut(duration: 0.3)) {
                toast = nil
            }
        }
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
    let isFavorite: Bool
    let onFavorite: () -> Void

    var body: some View {
        HStack(spacing: 12) {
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
            Spacer(minLength: 6)
            if song.duration > 0 {
                Text(formatTime(song.duration))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.white.opacity(0.55))
            }
            Button(action: onFavorite) {
                Image(systemName: isFavorite ? "heart.fill" : "heart")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(isFavorite ? Color.white : Color.white.opacity(0.45))
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce, value: isFavorite)
                    .shadow(color: isFavorite ? Brand.glow : Color.clear, radius: 6)
                    .frame(width: 36, height: 40)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle(scale: 0.8))
            .sensoryFeedback(.impact(weight: .light), trigger: isFavorite)
        }
        .padding(.vertical, 10)
        .padding(.leading, 10)
        .padding(.trailing, 4)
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
