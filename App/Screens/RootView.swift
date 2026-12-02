import SwiftUI

@MainActor
struct RootView: View {
    @Bindable var model: AppModel

    var body: some View {
        NavigationStack(path: $model.path) {
            Group {
                if let game = model.game {
                    if game.isMatch, !game.hasStarted, !game.finished {
                        MatchCountdownScreen(game: game, model: model)
                    } else { GameScreen(game: game, model: model).id(game.id) }
                } else if model.multiplayer.presented {
                    LobbyScreen(model: model)
                } else {
                    HomeScreen(model: model)
                }
            }
            .navigationDestination(for: AppRoute.self) { route in
                Group {
                    switch route {
                    case .howto: HowToPlayScreen()
                    case .leaderboard: LeaderboardScreen(store: model.leaderboard)
                    case .settings: SettingsScreen(model: model)
                    case .about: AboutScreen(store: model.leaderboard)
                    }
                }.toolbar(.visible, for: .navigationBar)
            }
        }
        .task {
            model.multiplayer.activate()
            await model.leaderboard.retryPending()
        }
    }
}
