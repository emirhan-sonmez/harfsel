import SwiftUI

@MainActor
struct ReactionPicker: View {
    let store: MatchmakingStore
    @Environment(MarketStore.self) private var market
    @State private var presented = false

    var body: some View {
        Button { presented = true } label: {
            Image(systemName: "face.smiling")
                .font(.body.bold())
                .frame(width: 44, height: 44)
                .background(.regularMaterial, in: Circle())
        }
        .accessibilityLabel("Tepki gönder")
        .popover(isPresented: $presented, arrowEdge: .top) {
            TimelineView(.periodic(from: .now, by: 0.25)) { _ in
                VStack(alignment: .leading, spacing: 10) {
                    Text("Tepkiler").font(.headline)
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(market.reactions, id: \.self) { value in
                                Button(value) {
                                    Task {
                                        if await store.sendReaction(value, owned: market.reactions) { presented = false }
                                    }
                                }
                                .font(.body).frame(minHeight: 44).buttonStyle(.bordered)
                                .disabled(!store.reactionReady)
                                .accessibilityLabel("\(value) tepkisini gönder")
                            }
                        }
                    }
                    if !store.reactionReady { Text("Yeni tepki için 3 saniye bekle.").font(.caption) }
                    if let message = store.reactionMessage { Text(message).font(.caption) }
                }
                .padding().frame(idealWidth: 320, maxWidth: 420)
            }
            .presentationCompactAdaptation(.popover)
        }
    }
}

@MainActor
struct ReactionBubbleView: View {
    let bubble: ReactionBubble?
    let nickname: String

    var body: some View {
        Group {
            if let bubble {
                TimelineView(.periodic(from: .now, by: 0.1)) { context in
                    if context.date < bubble.expires {
                        Text(bubble.value.reaction).font(.caption.bold())
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(.regularMaterial, in: Capsule())
                            .shadow(color: .black.opacity(0.1), radius: 3)
                            .accessibilityLabel("\(nickname): \(bubble.value.reaction)")
                            .accessibilityAddTraits(.updatesFrequently)
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }
}
