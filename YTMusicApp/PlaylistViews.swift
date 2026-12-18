import SwiftUI

struct PlaylistCover: View {
    let songs: [Song]
    let corner: CGFloat

    var body: some View {
        GeometryReader { geo in
            let side = geo.size.width
            let half = side / 2
            ZStack {
                if songs.count >= 4 {
                    VStack(spacing: 0) {
                        HStack(spacing: 0) {
                            ArtworkView(song: songs[0], size: half, corner: 0)
                            ArtworkView(song: songs[1], size: half, corner: 0)
                        }
                        HStack(spacing: 0) {
                            ArtworkView(song: songs[2], size: half, corner: 0)
                            ArtworkView(song: songs[3], size: half, corner: 0)
                        }
                    }
                } else if let first = songs.first {
                    ArtworkView(song: first, size: side, corner: 0)
                } else {
                    LinearGradient(colors: [Brand.glow, Brand.deep], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: "music.note.list")
                        .font(.system(size: max(side * 0.3, 12), weight: .bold))
                        .foregroundStyle(.white.opacity(0.9))
                }
            }
            .frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .stroke(Color.white.opacity(0.15), lineWidth: 1)
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

struct PlaylistCard: View {
    let playlist: Playlist
    let songs: [Song]
    let isPlaying: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            PlaylistCover(songs: Array(songs.prefix(4)), corner: 18)
                .shadow(color: Color.black.opacity(0.3), radius: 10, x: 0, y: 6)
                .overlay(alignment: .bottomTrailing) {
                    if isPlaying {
                        EqualizerBars(active: true, height: 14)
                            .padding(8)
                            .background(Color.black.opacity(0.45), in: Circle())
                            .padding(8)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
            Text(playlist.name)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.white)
                .lineLimit(1)
            Text(songs.count == 1 ? "1 song" : "\(songs.count) songs")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.65))
                .contentTransition(.numericText())
        }
        .padding(10)
        .glassCard(cornerRadius: 22)
        .contentShape(Rectangle())
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: isPlaying)
    }
}

struct PlaylistSongPicker: View {
    @EnvironmentObject private var library: Library
    @Environment(\.dismiss) private var dismiss
    let playlistID: String

    @State private var selected: Set<String> = []
    @State private var query = ""

    private var shownSongs: [Song] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return library.songs }
        return library.songs.filter {
            $0.title.localizedCaseInsensitiveContains(text) || $0.artist.localizedCaseInsensitiveContains(text)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(shownSongs) { song in
                    let isOn = selected.contains(song.id)
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                            if isOn {
                                selected.remove(song.id)
                            } else {
                                selected.insert(song.id)
                            }
                        }
                    } label: {
                        HStack(spacing: 12) {
                            ArtworkView(song: song, size: 46, corner: 10)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(song.title)
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Text(song.artist)
                                    .font(.caption)
                                    .foregroundStyle(.white.opacity(0.65))
                                    .lineLimit(1)
                            }
                            Spacer()
                            Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                                .font(.title2)
                                .foregroundStyle(isOn ? Color.white : Color.white.opacity(0.35))
                                .contentTransition(.symbolEffect(.replace))
                        }
                    }
                    .listRowBackground(Color.white.opacity(isOn ? 0.16 : 0.07))
                    .sensoryFeedback(.selection, trigger: isOn)
                }
            }
            .scrollContentBackground(.hidden)
            .searchable(text: $query, prompt: "Search your songs")
            .overlay {
                if library.songs.isEmpty {
                    ContentUnavailableView("No songs yet", systemImage: "music.note", description: Text("Download some songs first."))
                }
            }
            .navigationTitle(selected.isEmpty ? "Add songs" : "\(selected.count) selected")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) {
                            library.setSongs(selected, forPlaylist: playlistID)
                        }
                        dismiss()
                    }
                    .fontWeight(.bold)
                }
            }
            .tint(.white)
            .onAppear {
                selected = Set(library.playlist(id: playlistID)?.songIDs ?? [])
            }
        }
        .preferredColorScheme(.dark)
    }
}

struct PlaylistReorderView: View {
    @EnvironmentObject private var library: Library
    @Environment(\.dismiss) private var dismiss
    let playlistID: String

    @State private var items: [Song] = []

    var body: some View {
        NavigationStack {
            List {
                ForEach(items) { song in
                    HStack(spacing: 12) {
                        ArtworkView(song: song, size: 42, corner: 9)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(song.title)
                                .font(.body.weight(.semibold))
                                .lineLimit(1)
                            Text(song.artist)
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.65))
                                .lineLimit(1)
                        }
                    }
                    .listRowBackground(Color.white.opacity(0.07))
                }
                .onMove { source, destination in
                    items.move(fromOffsets: source, toOffset: destination)
                }
                .onDelete { offsets in
                    items.remove(atOffsets: offsets)
                }
            }
            .environment(\.editMode, .constant(.active))
            .scrollContentBackground(.hidden)
            .navigationTitle("Change order")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) {
                            library.reorderPlaylist(playlistID, order: items.map { $0.id })
                        }
                        dismiss()
                    }
                    .fontWeight(.bold)
                }
            }
            .tint(.white)
            .onAppear {
                if let playlist = library.playlist(id: playlistID) {
                    items = library.songs(in: playlist)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
