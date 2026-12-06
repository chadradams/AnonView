#if canImport(SwiftUI)
import SwiftUI

public struct BoardListView: View {
    @StateObject private var viewModel = BoardListViewModel()
    @AppStorage("favoriteBoardIDs") private var favoriteBoardIDs = ""
    private let selection: Binding<Board?>?

    public init(selection: Binding<Board?>? = nil) {
        self.selection = selection
    }

    private var favorites: Set<String> {
        Set(favoriteBoardIDs.split(separator: ",").map(String.init))
    }

    public var body: some View {
        let favorites = favorites
        let favoriteBoards = viewModel.boards.filter { favorites.contains($0.id) }
        let otherBoards = viewModel.boards.filter { !favorites.contains($0.id) }

        Group {
            if let selection {
                List(selection: selection) {
                    if !favoriteBoards.isEmpty {
                        Section("Favorites") {
                            ForEach(favoriteBoards) { board in
                                BoardRow(board: board, isFavorite: true) { toggleFavorite(board) }
                                    .tag(board)
                            }
                        }
                    }
                    Section("Boards") {
                        ForEach(otherBoards) { board in
                            BoardRow(board: board, isFavorite: false) { toggleFavorite(board) }
                                .tag(board)
                        }
                    }
                }
            } else {
                List {
                    if !favoriteBoards.isEmpty {
                        Section("Favorites") {
                            ForEach(favoriteBoards) { board in
                                navigationRow(board, isFavorite: true)
                            }
                        }
                    }
                    Section("Boards") {
                        ForEach(otherBoards) { board in
                            navigationRow(board, isFavorite: false)
                        }
                    }
                }
            }
        }
        .navigationTitle("Boards")
        .overlay {
            if viewModel.isLoading {
                ProgressView()
            } else if let errorMessage = viewModel.errorMessage {
                ContentUnavailableView {
                    Label("Unable to Load Boards", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(errorMessage)
                } actions: {
                    Button("Retry") { Task { await viewModel.loadBoards(forceRefresh: true) } }
                }
            }
        }
        .task { await viewModel.loadBoards() }
        .refreshable { await viewModel.loadBoards(forceRefresh: true) }
        #if os(macOS)
        .toolbar {
            Button {
                Task { await viewModel.loadBoards(forceRefresh: true) }
            } label: {
                Label("Refresh", systemImage: "arrow.clockwise")
            }
            .disabled(viewModel.isLoading)
        }
        #endif
    }

    private func navigationRow(_ board: Board, isFavorite: Bool) -> some View {
        HStack {
            NavigationLink(value: board) {
                BoardLabel(board: board)
            }
            FavoriteBoardButton(board: board, isFavorite: isFavorite) {
                toggleFavorite(board)
            }
        }
    }

    private func toggleFavorite(_ board: Board) {
        var updated = favorites
        if !updated.insert(board.id).inserted {
            updated.remove(board.id)
        }
        favoriteBoardIDs = updated.sorted().joined(separator: ",")
    }
}

private struct BoardRow: View {
    let board: Board
    let isFavorite: Bool
    let toggleFavorite: () -> Void

    var body: some View {
        HStack {
            BoardLabel(board: board)
            Spacer()
            FavoriteBoardButton(board: board, isFavorite: isFavorite, action: toggleFavorite)
        }
    }
}

private struct BoardLabel: View {
    let board: Board

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("/\(board.id)/")
                .font(.headline)
            Text(board.title.lightlyParsedHTML)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }
}

private struct FavoriteBoardButton: View {
    let board: Board
    let isFavorite: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: isFavorite ? "star.fill" : "star")
                .foregroundStyle(isFavorite ? .yellow : .secondary)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(isFavorite ? "Remove /\(board.id)/ from favorites" : "Add /\(board.id)/ to favorites")
    }
}

#Preview("Board List") {
    NavigationStack {
        BoardListView()
    }
}
#endif
