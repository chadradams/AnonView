#if canImport(SwiftUI)
import SwiftUI

public struct ThreadDetailView: View {
    private let board: Board
    private let threadID: Int
    @StateObject private var viewModel: ThreadViewModel
    @State private var selectedImageIndex: Int?
    @State private var scrollTargetPostID: Int?

    private let nsfwFilter = NSFWFilterService()
    private var isImageViewerPresented: Binding<Bool> {
        Binding(
            get: { selectedImageIndex != nil },
            set: { if !$0 { selectedImageIndex = nil } }
        )
    }
    private var attachments: [ImageAttachment] {
        viewModel.posts.compactMap { $0.attachment }
    }

    public init(board: Board, threadID: Int) {
        self.board = board
        self.threadID = threadID
        _viewModel = StateObject(wrappedValue: ThreadViewModel(boardID: board.id, threadID: threadID))
    }

    public var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(viewModel.posts) { post in
                        VStack(alignment: .leading, spacing: 8) {
                            PostHeader(post: post, boardID: board.id, threadID: threadID)

                            if let comment = post.comment, !comment.isEmpty {
                                if let parsed = try? AttributedString(markdown: comment.commentMarkdown) {
                                    Text(parsed)
                                        .font(.body)
                                } else {
                                    Text(comment.lightlyParsedHTML)
                                        .font(.body)
                                }
                            }

                            if let attachment = post.attachment,
                               let thumbURL = attachment.thumbnailURL(boardID: board.id) {
                                let shouldBlur = nsfwFilter.blurNSFWImages &&
                                    nsfwFilter.isNSFW(boardID: board.id, boardIsWorksafe: board.isWorksafe, spoiler: post.spoiler, subject: post.subject)

                                Button {
                                    selectedImageIndex = viewModel.posts.filter { $0.attachment != nil }.firstIndex { $0.id == post.id }
                                } label: {
                                    RemoteImageView(url: thumbURL)
                                        .frame(maxWidth: 240, minHeight: 120, maxHeight: 180)
                                        .clipShape(RoundedRectangle(cornerRadius: 8))
                                        .blur(radius: shouldBlur ? 14 : 0)
                                        .overlay {
                                            if shouldBlur {
                                                Text("Tap to reveal")
                                                    .font(.caption)
                                                    .foregroundStyle(.white)
                                                    .padding(8)
                                                    .background(.black.opacity(0.65), in: Capsule())
                                            }
                                        }
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Open attachment")
                            }

                            Divider()
                        }
                        .id(post.id)
                        .padding(.horizontal, 12)
                    }
                }
                .padding(.vertical, 10)
            }
            .onChange(of: scrollTargetPostID) { _, targetID in
                guard let targetID else { return }
                withAnimation {
                    proxy.scrollTo(targetID, anchor: .center)
                }
                scrollTargetPostID = nil
            }
        }
        .navigationTitle("Thread")
        .overlay {
            if viewModel.isLoading {
                ProgressView()
            } else if let errorMessage = viewModel.errorMessage {
                ContentUnavailableView {
                    Label("Unable to Load Thread", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(errorMessage)
                } actions: {
                    Button("Retry") { Task { await viewModel.loadPosts(forceRefresh: true) } }
                }
            }
        }
        .task { await viewModel.loadPosts() }
        .refreshable { await viewModel.loadPosts(forceRefresh: true) }
        #if os(macOS)
        .toolbar {
            Button {
                Task { await viewModel.loadPosts(forceRefresh: true) }
            } label: {
                Label("Refresh", systemImage: "arrow.clockwise")
            }
            .disabled(viewModel.isLoading)
        }
        #endif
        .environment(\.openURL, OpenURLAction { url in
            if let postID = postIDToScroll(for: url) {
                AppLogger.info("Navigating to linked post #\(postID)")
                scrollTargetPostID = postID
                return .handled
            }
            return .systemAction(url)
        })
#if os(macOS)
        .sheet(isPresented: isImageViewerPresented) {
            if let selectedImageIndex {
                ImageViewer(attachments: attachments, boardID: board.id, initialIndex: selectedImageIndex, posts: viewModel.posts)
            }
        }
#else
        .fullScreenCover(isPresented: isImageViewerPresented) {
            if let selectedImageIndex {
                ImageViewer(attachments: attachments, boardID: board.id, initialIndex: selectedImageIndex, posts: viewModel.posts)
            }
        }
#endif
    }

    private func postIDToScroll(for url: URL) -> Int? {
        if url.scheme == "anonview",
           url.host == "post",
           let id = Int(url.lastPathComponent),
           viewModel.posts.contains(where: { $0.id == id }) {
            return id
        }

        guard let host = url.host?.lowercased(),
              host == "boards.4chan.org" || host == "boards.4channel.org",
              url.path == "/\(board.id)/thread/\(threadID)" else { return nil }
        let fragment = url.fragment ?? ""
        if fragment.hasPrefix("p"), let id = Int(fragment.dropFirst()),
           viewModel.posts.contains(where: { $0.id == id }) {
            return id
        }

        return nil
    }
}

private struct PostHeader: View {
    let post: Post
    let boardID: String
    let threadID: Int

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                author
                Spacer(minLength: 8)
                metadata
            }
            VStack(alignment: .leading, spacing: 4) {
                author
                ViewThatFits(in: .horizontal) {
                    metadata
                    VStack(alignment: .leading, spacing: 4) {
                        if let url = URL(string: "https://boards.4chan.org/\(boardID)/thread/\(threadID)#p\(post.id)") {
                            Link("Original", destination: url)
                                .fontWeight(.semibold)
                        }
                        Text(Date(timeIntervalSince1970: post.timestamp), style: .time)
                        Text("#\(post.id)")
                            .monospaced()
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var author: some View {
        Text(post.author?.lightlyParsedHTML ?? "Anonymous")
            .font(.subheadline.weight(.semibold))
    }

    private var metadata: some View {
        HStack {
            if let url = URL(string: "https://boards.4chan.org/\(boardID)/thread/\(threadID)#p\(post.id)") {
                Link("Original", destination: url)
                    .font(.caption.weight(.semibold))
            }
            Text(Date(timeIntervalSince1970: post.timestamp), style: .time)
            Text("#\(post.id)")
                .monospaced()
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}

#Preview("Thread Detail") {
    NavigationStack {
        ThreadDetailView(
            board: Board(id: "g", title: "Technology", isWorksafe: true),
            threadID: 1
        )
    }
}
#endif
