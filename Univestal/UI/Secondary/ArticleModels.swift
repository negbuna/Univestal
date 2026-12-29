//
// ArticleModels.swift
//  Univestal
//
//  Created by Nathan Egbuna on 2/13/25.
//

import SwiftUI

struct ArticleCard: View {
    let article: Article
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let raw = article.imageUrl, let url = URL(string: raw) {
                Color.secondary.opacity(0.1)
                    .aspectRatio(1.85, contentMode: .fit)
                    .overlay {
                        AsyncImage(url: url) { image in
                            image.resizable().scaledToFill()
                        } placeholder: { Image(systemName: "newspaper").foregroundStyle(.secondary) }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .accessibilityHidden(true)
            }
            Text(article.source).font(.headline).foregroundStyle(.secondary)
            Text(article.title).font(.title3.bold()).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .multilineTextAlignment(.leading)
    }
}

struct ArticleDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let article: Article
    
    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if let imageUrl = article.imageUrl, let url = URL(string: imageUrl) {
                            AsyncImage(url: url) { image in
                                image
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                                    .frame(width: geometry.size.width, height: 250)
                                    .clipShape(Rectangle())
                            } placeholder: {
                                Rectangle()
                                    .fill(Color.gray.opacity(0.3))
                                    .frame(width: geometry.size.width, height: 250)
                            }
                        }
                        
                        VStack(alignment: .leading, spacing: 16) {
                            Text(article.title)
                                .font(.largeTitle)
                                .bold()
                            
                            if let snippet = article.snippet {
                                Text(snippet)
                                    .font(.body)
                            }
                            
                            if let url = URL(string: article.url) {
                                Link("Read full article on \(article.source)", destination: url)
                                    .font(.callout)
                                    .foregroundColor(.blue)
                            }
                        }
                        .padding()
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden(true)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "chevron.left")
                            .foregroundColor(.blue)
                    }
                }
            }
        }
    }
}

