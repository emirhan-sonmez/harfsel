import SwiftUI

@MainActor
struct HomeScreen: View {
    let model: AppModel
    @AppStorage("homeHowToShown") private var howToShown = false

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 20) {
                    HomeTopBar(model: model)
                    HomeWordmark(animate: !model.demo && model.path.isEmpty)
                        .padding(.vertical, 8)
                    HomeRaceCard(model: model)
                    HomeSoloCard(bestScore: model.stats.value.bestScore, play: model.play)
                    if let error = model.bankError {
                        bankFailure(error)
                    }
                    HomeDestinations()
                }
                .padding(.horizontal, geometry.size.width < 375 ? 16 : 24)
                .padding(.vertical, 20)
                .frame(maxWidth: 540)
                .frame(minHeight: geometry.size.height, alignment: .top)
                .frame(maxWidth: .infinity)
            }
        }
        .background { AppBackground() }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { Task { await model.notifications.refresh() } }
        .task { await model.multiplayer.refreshProfile() }
        .task {
            guard !model.demo, !howToShown, model.path.isEmpty else { return }
            howToShown = true
            model.path.append(.howto)
        }
    }

    private func bankFailure(_ error: String) -> some View {
        Surface {
            VStack(spacing: 8) {
                Label(error, systemImage: "exclamationmark.circle")
                    .font(.subheadline.bold())
                Text("Biraz sonra yeniden dene. Nasıl oynandığına göz atabilirsin.")
                    .font(.footnote).foregroundStyle(Color.secondary)
                Button("Yeniden dene", action: model.loadBank)
                    .frame(minHeight: 44)
                    .buttonStyle(.bordered)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
        }
    }
}
