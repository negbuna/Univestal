import SwiftUI

struct UVHubView: View {
    @EnvironmentObject private var news: News
    @State private var searchText = ""
    @State private var submitted = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 24) {
                    if let message = news.message {
                        Text(message).multilineTextAlignment(.center).foregroundStyle(.secondary)
                    } else if !news.isLoading && news.articles.isEmpty {
                        ContentUnavailableView.search(text: submitted)
                    }
                    ForEach(news.articles) { article in
                        NavigationLink(destination: ArticleDetailView(article: article)) {
                            ArticleCard(article: article)
                        }
                    }
                    if news.isLoading {
                        ProgressView().padding()
                    } else if news.hasMore {
                        Button("Load More") { Task { await news.nextPage() } }
                            .frame(minHeight: 44)
                    }
                }
                .padding()
                .frame(maxWidth: 680)
            }
            .refreshable { await news.refresh(submitted) }
            .searchable(text: $searchText, prompt: "Search")
            .onSubmit(of: .search) { submitted = searchText.trimmingCharacters(in: .whitespacesAndNewlines) }
            .onChange(of: searchText) { if searchText.isEmpty { submitted = "" } }
            .task(id: submitted) {
                if news.articles.isEmpty || news.query != submitted || news.message != nil {
                    await news.refresh(submitted)
                }
            }
            .navigationTitle("Top Stories")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
