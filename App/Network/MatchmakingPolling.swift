import Foundation

extension MatchmakingStore {
    func pollLobby() {
        lobbyTask?.cancel()
        guard !demo, let ticket else { return }
        let token = generation
        lobbyTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self, self.generation == token else { return }
                let nextPoll = ContinuousClock.now.advanced(by: .milliseconds(1000))
                do {
                    let response = try await self.api.lobby(ticket: ticket)
                    guard !Task.isCancelled, self.generation == token else { return }
                    self.synchronize(response, serverNow: response.value.serverNow)
                    self.lobby = response.value
                    self.message = nil
                    switch response.value.state {
                    case .waiting: break
                    case .expired:
                        self.ticket = nil
                        self.message = "Lobinin süresi doldu. Yeni bir yarışa katıl."
                        return
                    case .matched:
                        guard let match = response.value.match, match.players.count == 3,
                              match.players.contains(where: { $0.slot == match.you }),
                              Set(match.players.map(\.slot)).count == 3 else {
                            self.message = "Eşleşme bilgileri eksik. Yeniden kontrol ediliyor."
                            break
                        }
                        self.match = match
                        self.ticket = nil
                        let delay = Int64(Double(match.startAt) - self.serverNowMs)
                        let origin = ContinuousClock.now.advanced(by: .milliseconds(delay))
                        self.onMatch?(match, origin)
                        return
                    }
                } catch {
                    guard !Task.isCancelled, self.generation == token else { return }
                    self.message = self.errorMessage(error)
                    if case MultiplayerError.response(let code, _) = error, code == 404 || code == 410 {
                        self.ticket = nil
                        return
                    }
                }
                do { try await ContinuousClock().sleep(until: nextPoll) } catch { return }
            }
        }
    }

    func track(_ game: GameController) {
        progressTask?.cancel()
        guard !demo, let match, let deviceID else { return }
        let token = generation
        progressTask = Task { @MainActor [weak self, weak game] in
            while !Task.isCancelled {
                guard let self, let game, !game.finished, self.generation == token else { return }
                let nextPost = ContinuousClock.now.advanced(by: .milliseconds(600))
                if game.hasStarted, game.backgroundAt == nil {
                    let body = MatchProgress(matchId: match.matchId, deviceId: deviceID,
                                             stage: game.state.stageNumber ?? 3, phase: game.progressPhase,
                                             kasa: game.state.kasa, wordsSolved: game.wordsSolved,
                                             board: game.progressBoard)
                    do {
                        let response = try await self.api.progress(body)
                        guard !Task.isCancelled, self.generation == token else { return }
                        self.synchronize(response, serverNow: response.value.serverNow)
                        self.players = response.value.players
                        self.receiveReactions(response.value.reactions ?? [], serverNow: response.value.serverNow)
                        self.message = nil
                    } catch {
                        guard !Task.isCancelled, self.generation == token else { return }
                        self.message = "Rakiplerin bilgileri güncellenemedi. Oyun devam ediyor."
                    }
                }
                do { try await ContinuousClock().sleep(until: nextPost) } catch { return }
            }
        }
    }

    func pollResult() {
        resultTask?.cancel()
        guard !demo, let match, let deviceID, result?.state != .final else { return }
        let token = generation
        resultPolling = true
        resultTask = Task { @MainActor [weak self] in
            let end = ContinuousClock.now.advanced(by: .seconds(15 * 60))
            while !Task.isCancelled, ContinuousClock.now < end {
                guard let self, self.generation == token else { return }
                let nextPoll = ContinuousClock.now.advanced(by: .milliseconds(2000))
                do {
                    let response = try await self.api.result(matchID: match.matchId, deviceID: deviceID)
                    guard !Task.isCancelled, self.generation == token else { return }
                    self.synchronize(response, serverNow: response.value.serverNow)
                    self.result = response.value
                    if let livePlayers = response.value.players, !livePlayers.isEmpty {
                        self.players = livePlayers
                    }
                    self.message = nil
                    if response.value.state == .final {
                        self.resultPolling = false
                        self.onFinalResult?(match.matchId)
                        await self.refreshProfile()
                        return
                    }
                } catch {
                    guard !Task.isCancelled, self.generation == token else { return }
                    self.message = self.errorMessage(error)
                }
                do { try await ContinuousClock().sleep(until: min(nextPoll, end)) } catch { return }
            }
            guard let self, self.generation == token, !Task.isCancelled else { return }
            self.resultPolling = false
            self.message = "Sonuç henüz alınamadı. Yeniden kontrol edebilirsin."
        }
    }
}
