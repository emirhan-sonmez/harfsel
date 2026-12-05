import Foundation

enum MultiplayerDemo {
    static let profile = PlayerProfile(playerId: "demo-self", nickname: "İnceFikir", trophies: 760, coins: 1840, league: "Gümüş", matches: 28, wins: 12, bestSolo: 12480)
    static let players = [
        MatchPlayer(playerId: "demo-self", cosmetics: PublicCosmetics(frame: "frame.leaf", name: "name.mint"), slot: 0, nickname: "İnceFikir", trophies: 760, league: "Gümüş", bot: false),
        MatchPlayer(playerId: "demo-2", cosmetics: PublicCosmetics(frame: "frame.gold", name: "name.iris"), slot: 1, nickname: "MaviDefter", trophies: 840, league: "Altın", bot: false),
        MatchPlayer(playerId: "demo-bot1", cosmetics: PublicCosmetics(frame: "frame.wave", name: "name.gradient"), slot: 2, nickname: "KelimeGezgini", trophies: 710, league: "Gümüş", bot: true)
    ]
    static let match = MatchInfo(matchId: "demo-match", seed: 17, startAt: 0, you: 0, players: players)
    static let result = MatchResult(state: .final, serverNow: 0, standings: [
        MatchStanding(playerId: "demo-self", cosmetics: PublicCosmetics(frame: "frame.leaf", name: "name.mint"), slot: 0, nickname: "İnceFikir", score: 4120, rank: 1, bot: false),
        MatchStanding(playerId: "demo-2", cosmetics: PublicCosmetics(frame: "frame.gold", name: "name.iris"), slot: 1, nickname: "MaviDefter", score: 3680, rank: 2, bot: false),
        MatchStanding(playerId: "demo-bot1", cosmetics: PublicCosmetics(frame: "frame.wave", name: "name.gradient"), slot: 2, nickname: "KelimeGezgini", score: 3240, rank: 3, bot: true)
    ], you: MatchReward(rank: 1, trophiesDelta: 30, coinsDelta: 41, trophies: 790, coins: 1881, league: "Gümüş"))
}

extension MatchmakingStore {
    func configureDemo(screen: String) {
        guard demo else { return }
        presented = true
        message = nil
        lobby = LobbyResponse(you: 0, state: .waiting, seats: [
            LobbySeat(playerId: "demo-self", cosmetics: PublicCosmetics(frame: "frame.leaf", name: "name.mint"), nickname: "İnceFikir", trophies: 760, bot: false),
            LobbySeat(playerId: "demo-2", cosmetics: PublicCosmetics(frame: "frame.gold", name: "name.iris"), nickname: "MaviDefter", trophies: 840, bot: false)
        ], fillAt: 0, serverNow: 0, match: nil)
        match = screen == "lobby" ? nil : MultiplayerDemo.match
        players = [
            PlayerProgress(playerId: "demo-self", cosmetics: PublicCosmetics(frame: "frame.leaf", name: "name.mint"), slot: 0, nickname: "İnceFikir", stage: 2, phase: "stage", kasa: 1210, wordsSolved: 6, finished: false, score: nil),
            PlayerProgress(playerId: "demo-2", cosmetics: PublicCosmetics(frame: "frame.gold", name: "name.iris"), slot: 1, nickname: "MaviDefter", stage: 2, phase: "stage", kasa: 1140, wordsSolved: 5,
                           finished: false, score: nil,
                           board: LiveBoard(len: 5, rows: ["cpaap", "ccaaa"], typing: 3, lock: false)),
            PlayerProgress(playerId: "demo-bot1", cosmetics: PublicCosmetics(frame: "frame.wave", name: "name.gradient"), slot: 2, nickname: "KelimeGezgini", stage: 2, phase: "stage", kasa: 980, wordsSolved: 5,
                           finished: false, score: nil,
                           board: LiveBoard(len: 5, rows: ["caaaa", "xxxxx"], typing: 0, lock: false))
        ]
        result = screen == "match-result" ? MultiplayerDemo.result : nil
    }
}
