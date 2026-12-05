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
                    case .market: MarketScreen(store: model.market, selection: model.demoScreen == "market-frames" ? .frame : .tiles)
                    case .howto: HowToPlayScreen()
                    case .leaderboard: LeaderboardScreen(store: model.leaderboard)
                    case .settings: SettingsScreen(model: model)
                    case .about: AboutScreen(store: model.leaderboard)
                    case .notifications: NotificationsScreen(model: model)
                    case .notification(let id): NotificationDetailScreen(id: id, model: model)
                    }
                }.toolbar(.visible, for: .navigationBar)
            }
        }
        .environment(\.cosmetics, model.market.cosmetics)
        .environment(model.market)
        .environment(model.moderation)
        .onChange(of: model.market.cosmetics) { _, value in model.game?.sounds.cosmetics = value }
        .overlay(alignment: .top) {
            if let toast = model.market.rewardToast {
                Label(toast, systemImage: "gift.fill")
                    .font(.subheadline.bold()).padding(16)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
                    .padding().allowsHitTesting(false)
                    .accessibilityAddTraits(.updatesFrequently)
            } else if let banner = model.notifications.banner {
                NotificationBanner(
                    item: banner,
                    onTap: { model.openNotification(banner) },
                    onDismiss: { model.notifications.dismissBanner() }
                )
            }
        }
        .task {
            model.multiplayer.activate()
            await model.leaderboard.retryPending()
            await model.notifications.refresh()
        }
    }
}
