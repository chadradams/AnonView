#if canImport(SwiftUI)
import SwiftUI
import ImageIO
import AVKit
import VLCKit
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

public struct ImageViewer: View {
    let attachments: [ImageAttachment]
    let boardID: String
    let initialIndex: Int
    var posts: [Post] = []

    @State private var showComments = false

    @Environment(\.dismiss) private var dismiss
    @AppStorage("videoAudioEnabledByDefault") private var videoAudioEnabledByDefault = false
    @State private var currentIndex: Int?
    @State private var players: [Int: AVPlayer] = [:]
    @State private var webMPlayers: [Int: VLCMediaPlayer] = [:]
    @State private var mutedVideos: [Int: Bool] = [:]
    #if os(macOS)
    @FocusState private var viewerFocused: Bool
    #endif

    public var body: some View {
        GeometryReader { geometry in
            let division = activeDivision(in: geometry)
            let sideBySide = showComments && (division != nil || geometry.size.width >= 700)

            HStack(spacing: 0) {
                mediaViewer
                    .frame(width: sideBySide ? (division?.minX ?? geometry.size.width / 2) : geometry.size.width)

                if sideBySide {
                    if let division {
                        Color.black.frame(width: division.width)
                    }
                    commentsPanel
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .onChange(of: division != nil, initial: true) { _, folded in
                if folded { showComments = true }
            }
            .sheet(isPresented: Binding(
                get: { showComments && !sideBySide },
                set: { showComments = $0 }
            )) {
                NavigationStack {
                    commentsPanel
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { showComments = false }
                            }
                        }
                }
                .presentationDetents([.medium, .large])
            }
        }
    }

    private var mediaViewer: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if attachments.isEmpty {
                Text("No images available").foregroundStyle(.white)
            } else {
                ScrollView(.vertical) {
                    LazyVStack(spacing: 0) {
                        ForEach(attachments.indices, id: \.self) { index in
                            MediaPage(
                                attachment: attachments[index],
                                boardID: boardID,
                                isNearby: abs(index - (currentIndex ?? initialIndex)) <= 1,
                                isCurrent: index == currentIndex,
                                player: players[index],
                                webMPlayer: webMPlayers[index]
                            )
                            .containerRelativeFrame([.horizontal, .vertical])
                            .id(index)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollIndicators(.hidden)
                .scrollTargetBehavior(.paging)
                .scrollPosition(id: $currentIndex)
                .ignoresSafeArea()
            }

            VStack {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .frame(width: 44, height: 44)
                            .background(.black.opacity(0.6), in: Circle())
                    }
                    .accessibilityLabel("Close image viewer")
                    Spacer()
                    Button { showComments.toggle() } label: {
                        Image(systemName: "text.bubble")
                            .frame(width: 44, height: 44)
                            .background(.black.opacity(0.6), in: Circle())
                    }
                    .accessibilityLabel(showComments ? "Hide comments" : "Show comments")
                }
                .foregroundStyle(.white)
                .buttonStyle(.plain)
                if let index = currentIndex, attachments.indices.contains(index),
                   attachments[index].isVideo,
                   players[index] != nil || webMPlayers[index] != nil {
                    HStack {
                        Spacer()
                        Button {
                            setMuted(!(mutedVideos[index] ?? !videoAudioEnabledByDefault), for: index)
                        } label: {
                            Image(systemName: (mutedVideos[index] ?? !videoAudioEnabledByDefault) ? "speaker.slash.fill" : "speaker.wave.2.fill")
                                .font(.title2)
                                .frame(width: 44, height: 44)
                                .background(.black.opacity(0.6), in: Circle())
                        }
                        .accessibilityLabel((mutedVideos[index] ?? !videoAudioEnabledByDefault) ? "Unmute video" : "Mute video")
                        .buttonStyle(.plain)
                        .foregroundStyle(.white)
                    }
                }
                Spacer()
            }
            .padding(16)
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 20)
                .onEnded { value in
                    if value.startLocation.x < 35,
                       value.translation.width > 100,
                       abs(value.translation.width) > abs(value.translation.height) * 1.5 {
                        dismiss()
                    }
                }
        )
        #if os(macOS)
        .focusable()
        .focused($viewerFocused)
        .onMoveCommand { direction in
            guard let index = currentIndex else { return }
            let nextIndex: Int
            switch direction {
            case .up: nextIndex = index - 1
            case .down: nextIndex = index + 1
            default: return
            }
            guard attachments.indices.contains(nextIndex) else { return }
            withAnimation { currentIndex = nextIndex }
        }
        .onKeyPress(.escape) {
            dismiss()
            return .handled
        }
        #endif
        .onAppear {
            #if os(macOS)
            viewerFocused = true
            #endif
            guard !attachments.isEmpty else { return }
            currentIndex = min(max(initialIndex, 0), attachments.count - 1)
            updatePlayers()
        }
        .onChange(of: currentIndex) { _, _ in updatePlayers() }
        .onDisappear {
            for player in players.values { player.pause() }
            players.removeAll()
            for player in webMPlayers.values { player.stop() }
            webMPlayers.removeAll()
        }
    }

    private func activeDivision(in geometry: GeometryProxy) -> CGRect? {
        #if os(iOS)
        if #available(iOS 27.1, *) {
            return geometry.reservedRegions(kind: .division)
                .first { $0.isActive && $0.frame.height > $0.frame.width }?.frame
        }
        #endif
        return nil
    }

    private var currentPost: Post? {
        let imagePosts = posts.filter { $0.attachment != nil }
        guard let index = currentIndex, imagePosts.indices.contains(index) else { return nil }
        return imagePosts[index]
    }

    private var commentsPanel: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Comments")
                    .font(.headline)
                if let post = currentPost {
                    commentRow(post)
                    let pattern = #"href="[^"]*#p"# + String(post.id) + #"(?:["?]|$)"#
                    let replies = posts.filter {
                        $0.id != post.id &&
                        ($0.comment?.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil)
                    }
                    if replies.isEmpty {
                        Text("No replies to this post.")
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Replies").font(.headline)
                        ForEach(replies) { reply in
                            commentRow(reply)
                        }
                    }
                } else {
                    Text("No post available for this image.")
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }
        .background(.background)
    }

    private func commentRow(_ post: Post) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(post.author?.lightlyParsedHTML ?? "Anonymous")
                .font(.subheadline.weight(.semibold))
            Text("#\\(post.id)").font(.caption).foregroundStyle(.secondary)
            if let comment = post.comment, !comment.isEmpty {
                Text(comment.lightlyParsedHTML)
            } else {
                Text("No comment").foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func setMuted(_ muted: Bool, for index: Int) {
        mutedVideos[index] = muted
        players[index]?.isMuted = muted
        webMPlayers[index]?.audio?.isMuted = muted
    }

    private func updatePlayers() {
        guard let currentIndex, attachments.indices.contains(currentIndex) else { return }
        let nearby = Set((currentIndex - 1...currentIndex + 1).filter { attachments.indices.contains($0) })
        for (index, player) in players where !nearby.contains(index) {
            player.pause()
            players.removeValue(forKey: index)
        }
        for (index, player) in webMPlayers where !nearby.contains(index) {
            player.stop()
            webMPlayers.removeValue(forKey: index)
        }
        for index in nearby where attachments[index].ext.lowercased() == ".webm" && webMPlayers[index] == nil {
            if let url = attachments[index].imageURL(boardID: boardID) {
                let player = VLCMediaPlayer()
                player.media = VLCMedia(url: url)
                let muted = mutedVideos[index] ?? !videoAudioEnabledByDefault
                mutedVideos[index] = muted
                player.audio?.isMuted = muted
                webMPlayers[index] = player
            }
        }
        for index in nearby where attachments[index].isVideo && attachments[index].ext.lowercased() != ".webm" && players[index] == nil {
            if let url = attachments[index].imageURL(boardID: boardID) {
                let player = AVPlayer(url: url)
                let muted = mutedVideos[index] ?? !videoAudioEnabledByDefault
                mutedVideos[index] = muted
                player.isMuted = muted
                player.automaticallyWaitsToMinimizeStalling = true
                player.preroll(atRate: 1) { _ in }
                players[index] = player
            }
        }
        for (index, player) in players {
            if index == currentIndex {
                player.play()
            } else {
                player.pause()
            }
        }
    }
}

private struct MediaPage: View {
    let attachment: ImageAttachment
    let boardID: String
    let isNearby: Bool
    let isCurrent: Bool
    let player: AVPlayer?
    let webMPlayer: VLCMediaPlayer?

    @State private var thumbnail: Image?
    @State private var imageData: Data?
    @State private var loadFailed = false
    @State private var zoom: CGFloat = 1
    private let imageLoader = ImageLoader()

    var body: some View {
        ZStack {
            Color.black
            if isNearby {
                if attachment.isVideo {
                    if let webMPlayer {
                        WebMVideoPage(player: webMPlayer, url: attachment.imageURL(boardID: boardID), isCurrent: isCurrent)
                    } else if let player {
                        MediaVideoPage(player: player, url: attachment.imageURL(boardID: boardID), thumbnail: thumbnail)
                    } else {
                        placeholder
                    }
                } else if let imageData {
                    imageView(data: imageData)
                } else {
                    placeholder
                }
            }
        }
        .clipped()
        .task(id: isNearby) {
            guard isNearby else {
                imageData = nil
                thumbnail = nil
                zoom = 1
                return
            }
            loadFailed = false
            if let url = attachment.thumbnailURL(boardID: boardID),
               let data = try? await imageLoader.loadImageData(url: url),
               !Task.isCancelled {
                thumbnail = data.platformImage.map(Image.init)
            }
            guard !attachment.isVideo, !Task.isCancelled,
                  let url = attachment.imageURL(boardID: boardID) else { return }
            do {
                let data = try await imageLoader.loadImageData(url: url)
                guard !Task.isCancelled else { return }
                if attachment.mediaType == .image && PlatformImage(data: data) == nil {
                    loadFailed = true
                } else {
                    imageData = data
                }
            } catch {
                if !Task.isCancelled { loadFailed = true }
            }
        }
    }

    private var placeholder: some View {
        ZStack {
            if let thumbnail {
                thumbnail.resizable().scaledToFit()
            }
            if loadFailed {
                Text("Unable to load image").foregroundStyle(.white)
            } else {
                ProgressView().tint(.white)
            }
        }
    }

    @ViewBuilder
    private func imageView(data: Data) -> some View {
        #if canImport(UIKit)
        if attachment.mediaType == .animatedGIF {
            AnimatedGIFView(data: data)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .scaleEffect(zoom)
                .gesture(MagnificationGesture().onChanged { zoom = min(max($0, 1), 4) })
        } else if let image = UIImage(data: data) {
            Image(uiImage: image).resizable().scaledToFit()
                .scaleEffect(zoom)
                .gesture(MagnificationGesture().onChanged { zoom = min(max($0, 1), 4) })
        }
        #elseif canImport(AppKit)
        if attachment.mediaType == .animatedGIF {
            AnimatedGIFView(data: data)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .scaleEffect(zoom)
                .gesture(MagnificationGesture().onChanged { zoom = min(max($0, 1), 4) })
        } else if let image = NSImage(data: data) {
            Image(nsImage: image).resizable().scaledToFit()
                .scaleEffect(zoom)
                .gesture(MagnificationGesture().onChanged { zoom = min(max($0, 1), 4) })
        }
        #endif
    }
}

private struct MediaVideoPage: View {
    let player: AVPlayer
    let url: URL?
    let thumbnail: Image?
    @State private var failed = false

    var body: some View {
        ZStack {
            if let thumbnail {
                thumbnail.resizable().scaledToFit()
            }
            VideoSurface(player: player)
            if failed {
                VStack(spacing: 12) {
                    Text("Unable to play this video on this device.")
                    if let url {
                        Link("Open Video", destination: url)
                    }
                }
                .foregroundStyle(.white)
                .padding()
                .background(.black.opacity(0.8), in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .task(id: player.currentItem) {
            guard let item = player.currentItem else { return }
            while !Task.isCancelled {
                if item.status == .failed {
                    failed = true
                    break
                }
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
    }
}

private struct WebMVideoPage: View {
    let player: VLCMediaPlayer
    let url: URL?
    let isCurrent: Bool

    @State private var failed = false

    var body: some View {
        ZStack(alignment: .bottom) {
            VLCVideoSurface(player: player)
            if failed {
                VStack(spacing: 12) {
                    Text("Unable to play this video on this device.")
                    if let url {
                        Link("Open Video", destination: url)
                    }
                }
                .foregroundStyle(.white)
                .padding()
                .background(.black.opacity(0.8), in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .onChange(of: isCurrent, initial: true) { _, current in
            if current {
                player.play()
            } else {
                player.pause()
            }
        }
        .onDisappear {
            player.pause()
        }
        .task(id: isCurrent) {
            guard isCurrent else { return }
            while !Task.isCancelled {
                if player.state == .error {
                    failed = true
                    break
                }
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
    }
}

#if canImport(UIKit)
private struct VideoSurface: UIViewControllerRepresentable {
    let player: AVPlayer

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        controller.showsPlaybackControls = false
        controller.player = player
        controller.view.isUserInteractionEnabled = false
        return controller
    }

    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
        controller.player = player
    }
}
#elseif canImport(AppKit)
private struct VideoSurface: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .none
        view.player = player
        return view
    }

    func updateNSView(_ view: AVPlayerView, context: Context) {
        view.player = player
    }
}
#endif

#if canImport(UIKit)
private struct VLCVideoSurface: UIViewRepresentable {
    let player: VLCMediaPlayer

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .black
        view.isUserInteractionEnabled = false
        player.drawable = view
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        if player.drawable as? UIView !== view {
            player.drawable = view
        }
    }
}
#elseif canImport(AppKit)
private struct VLCVideoSurface: NSViewRepresentable {
    let player: VLCMediaPlayer

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        player.drawable = view
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        if player.drawable as? NSView !== view {
            player.drawable = view
        }
    }
}
#endif

// MARK: - Animated GIF helper views

/// Plays an animated GIF using the platform's native image view.
/// Falls back to showing the first frame when the data contains only one frame.
#if canImport(UIKit)
private struct AnimatedGIFView: UIViewRepresentable {
    let data: Data

    func makeUIView(context: Context) -> UIImageView {
        let view = UIImageView()
        view.contentMode = .scaleAspectFit
        view.clipsToBounds = true
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        view.setContentHuggingPriority(.defaultLow, for: .vertical)
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        return view
    }

    func updateUIView(_ view: UIImageView, context: Context) {
        view.image = Self.animatedImage(from: data) ?? UIImage(data: data)
    }

    /// Decodes all GIF frames via ImageIO and assembles an animated UIImage.
    private static func animatedImage(from data: Data) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let count = CGImageSourceGetCount(source)
        guard count > 1 else { return nil }

        let defaultFrameDelay = 0.1
        var frames: [UIImage] = []
        var totalDuration: Double = 0

        for i in 0..<count {
            guard let cgImage = CGImageSourceCreateImageAtIndex(source, i, nil) else { continue }
            frames.append(UIImage(cgImage: cgImage))
            let props = CGImageSourceCopyPropertiesAtIndex(source, i, nil) as? [CFString: Any]
            let gifProps = props?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            let delay = (gifProps?[kCGImagePropertyGIFUnclampedDelayTime] as? Double)
                ?? (gifProps?[kCGImagePropertyGIFDelayTime] as? Double)
                ?? defaultFrameDelay
            totalDuration += max(delay, 0.01)
        }

        return frames.isEmpty ? nil : UIImage.animatedImage(with: frames, duration: totalDuration)
    }
}
#elseif canImport(AppKit)
private struct AnimatedGIFView: NSViewRepresentable {
    let data: Data

    func makeNSView(context: Context) -> NSImageView {
        let view = NSImageView()
        view.imageScaling = .scaleProportionallyUpOrDown
        view.animates = true
        return view
    }

    func updateNSView(_ view: NSImageView, context: Context) {
        view.image = NSImage(data: data)
    }
}
#endif

// MARK: - Platform image helper

private extension Data {
    var platformImage: PlatformImage? {
        PlatformImage(data: self)
    }
}

#if canImport(UIKit)
private typealias PlatformImage = UIImage
#elseif canImport(AppKit)
private typealias PlatformImage = NSImage
#endif

#Preview("Image Viewer") {
    ImageViewer(
        attachments: [ImageAttachment(tim: 1700000000000, ext: ".jpg")],
        boardID: "g",
        initialIndex: 0
    )
}

#endif
