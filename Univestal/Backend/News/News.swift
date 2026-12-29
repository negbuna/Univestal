import Foundation
import Combine

@MainActor
final class News: ObservableObject {
    @Published private(set) var articles: [Article] = []
    @Published private(set) var isLoading = false
    @Published private(set) var message: String?
    @Published private(set) var hasMore = false
    private(set) var query = ""
    private var page = 0
    private var requestID = UUID()
    private let apiKey: String
    private let load: (URL) async throws -> (Data, URLResponse)
    private let limiter: NewsRequestManager

    init(apiKey: String = Config.newsKey, limiter: NewsRequestManager = .shared,
         load: @escaping (URL) async throws -> (Data, URLResponse) = { try await URLSession.shared.data(from: $0) }) {
        self.apiKey = apiKey
        self.limiter = limiter
        self.load = load
    }

    func refresh(_ search: String) async {
        await fetch(search.trimmingCharacters(in: .whitespacesAndNewlines), number: 1)
    }

    func nextPage() async {
        guard hasMore, !isLoading else { return }
        await fetch(query, number: page + 1)
    }

    private func fetch(_ search: String, number: Int) async {
        let id = UUID()
        requestID = id
        isLoading = true
        message = nil
        defer { if id == requestID { isLoading = false } }
        guard !apiKey.isEmpty else {
            message = "Live news isn’t configured. You can still explore Learn and practice trading."
            return
        }

        var parts = URLComponents(string: "https://api.thenewsapi.com/v1/news/all")
        let since = Date.now.addingTimeInterval(-7 * 86400).ISO8601Format().prefix(10)
        parts?.queryItems = [
            URLQueryItem(name: "api_token", value: apiKey),
            URLQueryItem(name: "search", value: search.isEmpty ? "us markets" : search),
            URLQueryItem(name: "categories", value: "business,general"),
            URLQueryItem(name: "language", value: "en"),
            URLQueryItem(name: "published_after", value: String(since)),
            URLQueryItem(name: "page", value: String(number)),
            URLQueryItem(name: "limit", value: "3")
        ]
        guard let url = parts?.url else { message = "Check your search and try again."; return }
        if !search.isEmpty && search != query {
            let delay = await limiter.reserveSearch()
            guard id == requestID else { return }
            if let delay {
                message = "Search is limited. Try again in \(delay) min. Previous stories are still shown."
                return
            }
        }
        do {
            let (data, response) = try await load(url)
            guard id == requestID, !Task.isCancelled else { return }
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard (200...299).contains(status) else {
                message = status == 429 ? "News limit reached. Please try again later." : "News is unavailable. Try again later."
                return
            }
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .custom { decoder in
                let value = try decoder.singleValueContainer().decode(String.self)
                let formatter = ISO8601DateFormatter()
                formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
                if let date = formatter.date(from: value) ?? ISO8601DateFormatter().date(from: value) { return date }
                throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid date"))
            }
            let result = try decoder.decode(NewsResponse.self, from: data)
            let previous = number == 1 ? [] : articles
            var ids = Set(previous.map(\.id))
            let additions = result.data.filter { ids.insert($0.id).inserted }
            articles = previous + additions
            query = search
            page = number
            hasMore = !additions.isEmpty && number * max(1, result.meta.limit) < result.meta.found
        } catch {
            guard id == requestID, !Task.isCancelled else { return }
            message = "Couldn’t load stories. Check your connection and try again."
        }
    }
}
