import SwiftUI

struct YouTubeSearchView: View {
    @ObservedObject var model: YouTubeSearchModel
    @EnvironmentObject private var library: Library
    @EnvironmentObject private var player: Player
    @EnvironmentObject private var downloader: Downloader
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool
    @State private var message: String?

    private var queryIsEmpty: Bool {
        model.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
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
        ZStack {
            Brand.playerBackground
                .ignoresSafeArea()
            VStack(spacing: 14) {
                topBar
                searchBar
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        content
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
                    .padding(.bottom, 30)
                    .animation(.spring(response: 0.45, dampingFraction: 0.85), value: model.isLoading)
                    .animation(.spring(response: 0.45, dampingFraction: 0.85), value: model.recent)
                }
                .scrollDismissesKeyboard(.interactively)
                .scrollIndicators(.hidden)
            }
            .padding(.top, 18)
        }
        .foregroundStyle(.white)
        .onAppear {
            if model.results.isEmpty && model.errorText == nil {
                focused = true
            }
        }
        .alert(message ?? "", isPresented: alertBinding) {
            Button("OK", role: .cancel) {}
        }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            WaveLogo(size: 40, animated: model.isLoading)
            VStack(alignment: .leading, spacing: 1) {
                Text("SEARCH")
                    .font(.caption2.weight(.bold))
                    .tracking(3)
                    .foregroundStyle(.white.opacity(0.7))
                Text("YOUTUBE")
                    .font(.system(size: 22, weight: .heavy))
                    .fontWidth(.expanded)
            }
            Spacer()
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.headline.weight(.bold))
                    .frame(width: 40, height: 40)
                    .background(Color.white.opacity(0.15), in: Circle())
            }
            .buttonStyle(PressableStyle())
        }
        .padding(.horizontal, 18)
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.white.opacity(0.7))
                    .symbolEffect(.pulse, isActive: model.isLoading)
                TextField("", text: $model.query, prompt: Text("Song or artist").foregroundStyle(.white.opacity(0.45)))
                    .focused($focused)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .foregroundStyle(.white)
                    .tint(.white)
                    .onSubmit {
                        startSearch()
                    }
                if !model.query.isEmpty {
                    Button {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                            model.clear()
                        }
                        focused = true
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    .transition(.scale.combined(with: .opacity))
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 50)
            .background(Color.black.opacity(0.25), in: Capsule())
            .overlay(Capsule().stroke(Color.white.opacity(focused ? 0.7 : 0.15), lineWidth: focused ? 1.5 : 1))
            .animation(.easeInOut(duration: 0.2), value: focused)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: model.query.isEmpty)
            Button {
                startSearch()
            } label: {
                Image(systemName: "arrow.right")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(Brand.red)
                    .frame(width: 50, height: 50)
                    .background(Color.white, in: Circle())
                    .shadow(color: Color.black.opacity(0.25), radius: 10, x: 0, y: 5)
            }
            .buttonStyle(PressableStyle())
            .disabled(queryIsEmpty)
            .opacity(queryIsEmpty ? 0.6 : 1)
        }
        .padding(.horizontal, 16)
    }

    @ViewBuilder
    private var content: some View {
        if model.isLoading {
            ForEach(0..<6, id: \.self) { index in
                SkeletonRow(delay: Double(index) * 0.12)
                    .transition(.opacity)
            }
        } else if let error = model.errorText {
            errorView(error)
                .transition(.scale(scale: 0.95).combined(with: .opacity))
        } else if model.results.isEmpty {
            idleView
                .transition(.opacity)
        } else {
            Text("RESULTS FOR \"\(model.searchedFor.uppercased())\"")
                .font(.caption.weight(.bold))
                .tracking(1.5)
                .foregroundStyle(.white.opacity(0.7))
                .lineLimit(1)
                .padding(.leading, 4)
            ForEach(Array(model.results.enumerated()), id: \.element.id) { index, result in
                SearchResultRow(result: result, status: status(for: result), index: index) {
                    handle(result)
                }
                .scrollTransition(.interactive, axis: .vertical) { view, phase in
                    view
                        .opacity(phase.isIdentity ? 1 : 0.4)
                        .scaleEffect(phase.isIdentity ? 1 : 0.94)
                }
            }
            Text("Tap a song to save it to My Music.")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.6))
                .frame(maxWidth: .infinity)
                .padding(.top, 8)
        }
    }

    private var idleView: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !model.recent.isEmpty {
                HStack {
                    Text("RECENT")
                        .font(.caption.weight(.bold))
                        .tracking(2)
                        .foregroundStyle(.white.opacity(0.7))
                    Spacer()
                    Button("Clear") {
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                            model.clearRecent()
                        }
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                }
                .padding(.horizontal, 4)
                ForEach(model.recent, id: \.self) { term in
                    HStack(spacing: 12) {
                        Image(systemName: "clock.arrow.circlepath")
                            .foregroundStyle(.white.opacity(0.7))
                        Text(term)
                            .font(.body.weight(.medium))
                            .lineLimit(1)
                        Spacer()
                        Button {
                            withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                                model.removeRecent(term)
                            }
                        } label: {
                            Image(systemName: "xmark")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.white.opacity(0.6))
                                .frame(width: 32, height: 32)
                        }
                    }
                    .padding(.leading, 14)
                    .padding(.trailing, 6)
                    .frame(height: 48)
                    .glassCard(cornerRadius: 16)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        focused = false
                        model.run(term)
                    }
                    .transition(.move(edge: .leading).combined(with: .opacity))
                }
            }
            VStack(spacing: 14) {
                ZStack {
                    PulseRings(active: true, spread: 0.9)
                        .frame(width: 84, height: 84)
                    WaveLogo(size: 76)
                }
                .padding(.top, 8)
                Text("Find any song")
                    .font(.title3.weight(.bold))
                Text("Type a song or an artist, then tap a result to save it to My Music.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.8))
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(24)
            .glassCard()
            .padding(.top, model.recent.isEmpty ? 0 : 10)
        }
    }

    private func errorView(_ text: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 40, weight: .bold))
                .symbolEffect(.pulse)
            Text(text)
                .font(.body.weight(.medium))
                .multilineTextAlignment(.center)
            Button {
                model.retry()
            } label: {
                Label("Try again", systemImage: "arrow.clockwise")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Brand.red)
                    .padding(.horizontal, 20)
                    .frame(height: 44)
                    .background(Color.white, in: Capsule())
            }
            .buttonStyle(PressableStyle())
        }
        .frame(maxWidth: .infinity)
        .padding(24)
        .glassCard()
    }

    private func startSearch() {
        guard !queryIsEmpty else { return }
        focused = false
        model.run()
    }

    private func status(for result: YouTubeResult) -> SearchResultRow.Status {
        if library.contains(id: result.id) {
            return .saved
        }
        guard let job = downloader.jobs.first(where: { $0.videoID == result.id }) else {
            return .idle
        }
        switch job.state {
        case .waiting, .fetching:
            return .preparing
        case .downloading, .finishing:
            return .downloading(job.progress)
        case .done:
            return .idle
        case .failed:
            return .failed
        }
    }

    private func handle(_ result: YouTubeResult) {
        switch status(for: result) {
        case .saved:
            guard let song = library.songs.first(where: { $0.id == result.id }) else { return }
            if player.current?.id != song.id {
                player.play(song, in: library.songs)
            } else if !player.isPlaying {
                player.resume()
            }
            dismiss()
        case .idle, .failed:
            if let error = downloader.enqueue(result.id, title: result.title) {
                message = error
            }
        case .preparing, .downloading:
            break
        }
    }
}

struct SearchResultRow: View {
    enum Status: Equatable {
        case idle
        case preparing
        case downloading(Double)
        case saved
        case failed
    }

    let result: YouTubeResult
    let status: Status
    let index: Int
    let action: () -> Void

    @State private var shown = false

    private var statusText: String? {
        switch status {
        case .idle:
            return nil
        case .preparing:
            return "Getting ready…"
        case .downloading(let value):
            return "Downloading \(Int(value * 100))%"
        case .saved:
            return "In your songs · tap to play"
        case .failed:
            return "Failed · tap to try again"
        }
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                thumbnail
                VStack(alignment: .leading, spacing: 4) {
                    Text(result.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Text(result.channel)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(1)
                    if let statusText {
                        Text(statusText)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .contentTransition(.numericText())
                    } else if !result.views.isEmpty {
                        Text(result.views)
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.5))
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                badge
            }
            .padding(10)
            .glassCard(cornerRadius: 20, highlighted: status == .saved)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle(scale: 0.97))
        .opacity(shown ? 1 : 0)
        .offset(y: shown ? 0 : 24)
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.8).delay(Double(min(index, 8)) * 0.05)) {
                shown = true
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: status)
        .sensoryFeedback(.success, trigger: status == .saved) { _, isSaved in
            isSaved
        }
    }

    private var thumbnail: some View {
        AsyncImage(url: result.thumbnail, transaction: Transaction(animation: .easeOut(duration: 0.3))) { phase in
            switch phase {
            case .success(let image):
                image
                    .resizable()
                    .scaledToFill()
            default:
                LinearGradient(colors: [Brand.glow.opacity(0.6), Brand.deep], startPoint: .topLeading, endPoint: .bottomTrailing)
            }
        }
        .frame(width: 124, height: 70)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(alignment: .bottomTrailing) {
            Text(result.length)
                .font(.caption2.weight(.bold).monospacedDigit())
                .foregroundStyle(.white)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(Color.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                .padding(5)
        }
    }

    private var badge: some View {
        ZStack {
            switch status {
            case .idle:
                Circle()
                    .fill(Color.white)
                Image(systemName: "arrow.down")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(Brand.red)
            case .preparing:
                Circle()
                    .fill(Color.white.opacity(0.15))
                ProgressView()
                    .tint(.white)
            case .downloading(let value):
                Circle()
                    .stroke(Color.white.opacity(0.2), lineWidth: 4)
                Circle()
                    .trim(from: 0, to: CGFloat(min(max(value, 0.03), 1)))
                    .stroke(Color.white, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .shadow(color: Brand.glow, radius: 4)
            case .saved:
                Circle()
                    .fill(Color.white.opacity(0.22))
                Image(systemName: "play.fill")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .transition(.scale.combined(with: .opacity))
            case .failed:
                Circle()
                    .fill(Color.black.opacity(0.3))
                Image(systemName: "arrow.clockwise")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: 40, height: 40)
    }
}

struct SkeletonRow: View {
    let delay: Double
    @State private var dimmed = false

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white.opacity(0.14))
                .frame(width: 124, height: 70)
            VStack(alignment: .leading, spacing: 8) {
                Capsule()
                    .fill(Color.white.opacity(0.16))
                    .frame(height: 12)
                Capsule()
                    .fill(Color.white.opacity(0.12))
                    .frame(width: 120, height: 10)
                Capsule()
                    .fill(Color.white.opacity(0.08))
                    .frame(width: 70, height: 8)
            }
            Spacer(minLength: 0)
            Circle()
                .fill(Color.white.opacity(0.12))
                .frame(width: 40, height: 40)
        }
        .padding(10)
        .glassCard(cornerRadius: 20)
        .opacity(dimmed ? 0.4 : 1)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true).delay(delay)) {
                dimmed = true
            }
        }
    }
}
