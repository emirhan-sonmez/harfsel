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

    static let finishedPlayers = [
        PlayerProgress(playerId: "demo-self", cosmetics: PublicCosmetics(frame: "frame.leaf", name: "name.mint"), slot: 0, nickname: "İnceFikir", stage: 3, phase: "finished", kasa: 3420, wordsSolved: 18, finished: true, score: 3420),
        PlayerProgress(playerId: "demo-2", cosmetics: PublicCosmetics(frame: "frame.gold", name: "name.iris"), slot: 1, nickname: "MaviDefter", stage: 3, phase: "stage3", kasa: 2480, wordsSolved: 14, finished: false, score: nil),
        PlayerProgress(playerId: "demo-bot1", cosmetics: PublicCosmetics(frame: "frame.wave", name: "name.gradient"), slot: 2, nickname: "KelimeGezgini", stage: 2, phase: "stage", kasa: 1920, wordsSolved: 11, finished: false, score: nil)
    ]

    static func notifications(now: Date = Date()) -> [InboxNotification] {
        let baseMs = Int64(now.timeIntervalSince1970 * 1000)
        return [
            InboxNotification(
                id: "demo-notif-1",
                kind: "matchResult",
                createdAt: baseMs - 12 * 60 * 1000,
                readAt: nil,
                payload: MatchResultNotification(
                    matchId: "demo-match-1",
                    rank: 2,
                    score: 3120,
                    standings: [
                        NotificationStanding(slot: 1, nickname: "MaviDefter", score: 3680, rank: 1, bot: false, cosmetics: PublicCosmetics(frame: "frame.gold", name: "name.iris")),
                        NotificationStanding(slot: 0, nickname: "İnceFikir", score: 3120, rank: 2, bot: false, cosmetics: PublicCosmetics(frame: "frame.leaf", name: "name.mint")),
                        NotificationStanding(slot: 2, nickname: "KelimeGezgini", score: 2740, rank: 3, bot: true, cosmetics: PublicCosmetics(frame: "frame.wave", name: "name.gradient"))
                    ],
                    trophiesDelta: 10,
                    coinsDelta: 45,
                    trophies: 770,
                    league: "Gümüş",
                    you: 0,
                    coins: 1885
                )
            ),
            InboxNotification(
                id: "demo-notif-2",
                kind: "matchResult",
                createdAt: baseMs - 2 * 60 * 60 * 1000,
                readAt: nil,
                payload: MatchResultNotification(
                    matchId: "demo-match-2",
                    rank: 1,
                    score: 4120,
                    standings: [
                        NotificationStanding(slot: 0, nickname: "İnceFikir", score: 4120, rank: 1, bot: false, cosmetics: PublicCosmetics(frame: "frame.leaf", name: "name.mint")),
                        NotificationStanding(slot: 1, nickname: "Atlas", score: 3540, rank: 2, bot: false, cosmetics: PublicCosmetics(frame: "frame.silver", name: "name.saffron")),
                        NotificationStanding(slot: 2, nickname: "Defne", score: 2980, rank: 3, bot: true, cosmetics: PublicCosmetics(frame: "frame.none", name: "name.default"))
                    ],
                    trophiesDelta: 30,
                    coinsDelta: 59,
                    trophies: 760,
                    league: "Gümüş",
                    you: 0,
                    coins: 1840
                )
            ),
            InboxNotification(
                id: "demo-notif-3",
                kind: "matchResult",
                createdAt: baseMs - 26 * 60 * 60 * 1000,
                readAt: baseMs - 25 * 60 * 60 * 1000,
                payload: MatchResultNotification(
                    matchId: "demo-match-3",
                    rank: 3,
                    score: 1840,
                    standings: [
                        NotificationStanding(slot: 1, nickname: "Lodos", score: 2940, rank: 1, bot: false, cosmetics: PublicCosmetics(frame: "frame.star", name: "name.rose")),
                        NotificationStanding(slot: 2, nickname: "Papatya", score: 2410, rank: 2, bot: true, cosmetics: PublicCosmetics(frame: "frame.none", name: "name.default")),
                        NotificationStanding(slot: 0, nickname: "İnceFikir", score: 1840, rank: 3, bot: false, cosmetics: PublicCosmetics(frame: "frame.leaf", name: "name.mint"))
                    ],
                    trophiesDelta: -12,
                    coinsDelta: 27,
                    trophies: 730,
                    league: "Gümüş",
                    you: 0,
                    coins: 1781
                )
            )
        ]
    }
}

extension MatchmakingStore {
    func configureDemo(screen: String) {
        guard demo else { return }
        presented = true
        message = nil
        finishMessage = screen == "match-finished" ? "Oyun kaydın onaylandı." : nil
        lobby = LobbyResponse(you: 0, state: .waiting, seats: [
            LobbySeat(playerId: "demo-self", cosmetics: PublicCosmetics(frame: "frame.leaf", name: "name.mint"), nickname: "İnceFikir", trophies: 760, bot: false),
            LobbySeat(playerId: "demo-2", cosmetics: PublicCosmetics(frame: "frame.gold", name: "name.iris"), nickname: "MaviDefter", trophies: 840, bot: false)
        ], fillAt: 0, serverNow: 0, match: nil)
        match = screen == "lobby" ? nil : MultiplayerDemo.match
        players = screen == "match-finished" ? MultiplayerDemo.finishedPlayers : [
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
