#if canImport(SwiftUI)
import SwiftUI

@MainActor
public final class ThreadListViewModel: ObservableObject {
    @Published public private(set) var threads: [ThreadSummary] = []
    @Published public private(set) var isLoading = false
    @Published public private(set) var errorMessage: String?

    private let board: Board
    private let apiClient: APIClient
    private let cacheManager: CacheManager
    private let imageLoader: ImageLoader

    public init(board: Board, apiClient: APIClient = APIClient(), cacheManager: CacheManager = .shared) {
        self.board = board
        self.apiClient = apiClient
        self.cacheManager = cacheManager
        self.imageLoader = ImageLoader(cacheManager: cacheManager)
    }

    public func filteredThreads(matching query: String) -> [ThreadSummary] {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuery.isEmpty else { return threads }
        let isNumericQuery = trimmedQuery.allSatisfy(\.isNumber)

        return threads.filter { thread in
            if isNumericQuery, String(thread.id).contains(trimmedQuery) {
                return true
            }

            return thread.subject?.lightlyParsedHTML.localizedCaseInsensitiveContains(trimmedQuery) == true ||
                thread.comment?.lightlyParsedHTML.localizedCaseInsensitiveContains(trimmedQuery) == true ||
                thread.author?.lightlyParsedHTML.localizedCaseInsensitiveContains(trimmedQuery) == true
        }
    }

    public func loadThreads(forceRefresh: Bool = false) async {
        AppLogger.info("Loading threads for /\(board.id)/ (forceRefresh: \(forceRefresh))")
        isLoading = true
        defer { isLoading = false }
        errorMessage = nil

        let cacheKey = "json:catalog:\(board.id)"
        if !forceRefresh,
           let cached = cacheManager.cachedData(forKey: cacheKey),
           let decoded = try? JSONDecoder().decode([ThreadSummary].self, from: cached) {
            AppLogger.info("Loaded catalog from cache for /\(board.id)/: \(decoded.count) threads")
            threads = decoded
            return
        }

        do {
            let remoteThreads = try await apiClient.fetchCatalog(boardID: board.id)
            threads = remoteThreads
            cacheManager.cache(data: try JSONEncoder().encode(remoteThreads), forKey: cacheKey)
            AppLogger.info("Loaded catalog from network for /\(board.id)/: \(remoteThreads.count) threads")
            let thumbURLs = remoteThreads.compactMap { $0.attachment?.thumbnailURL(boardID: board.id) }
            imageLoader.prefetch(urls: thumbURLs)
        } catch {
            AppLogger.error("Failed to load catalog for /\(board.id)/: \(error.localizedDescription)")
            errorMessage = error.localizedDescription
        }
    }
}
#endif
