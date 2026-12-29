//
//  Learn.swift
//  Univestal
//
//  Created by Nathan Egbuna on 11/28/24.
//

import SwiftUI

struct LearnDetailView: View {
    let topic: Topic
    
    var body: some View {
        ScrollView {
            Text(topic.description)
                .frame(maxWidth: 620, alignment: .leading)
                .padding()
                .textSelection(.enabled)
        }
        .navigationTitle(topic.question)
        .navigationBarTitleDisplayMode(.inline)
        .globeOverlay()
    }
}

#Preview {
    Learn()
}

struct Learn: View {
    @State var text: String = ""
    @Environment(\.dismiss) private var dismiss
    
    var filteredTopics: [Topic] {
        if text.isEmpty {
            return Topics.allTopics
        } else {
            return Topics.allTopics.filter { $0.question.localizedCaseInsensitiveContains(text) }
        }
    }
    
    var body: some View {
        NavigationStack {
            List(filteredTopics) { topic in
                NavigationLink(destination: LearnDetailView(topic: topic)) {
                    Text(topic.question)
                        .padding()
                }
            }
            .navigationTitle("Learn")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden(true)
            .searchable(text: $text, prompt: "Search")
            .overlay { if filteredTopics.isEmpty { ContentUnavailableView.search(text: text) } }
        }
    }
}
