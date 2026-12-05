import Foundation

extension MatchmakingStore {
    func finish(_ game: GameController) {
        progressTask?.cancel()
        guard !demo, let match, let deviceID else { return }
        let entry = PendingMatchFinish(matchId: match.matchId, deviceId: deviceID, log: game.log)
        if !pending.contains(where: { $0.id == entry.id }) { pending.append(entry) }
        finishMessage = game.forfeited
            ? "Yarıştan ayrıldın. Bu yarıştaki puanın 0."
            : "Oyun kaydın doğrulanmak üzere gönderiliyor."
        savePending()
        retryFinishes()
    }

    func savePending() {
        guard pendingLoaded else { return }
        do {
            try LocalFiles.write(pending, to: "pending-matches.json")
            pendingSaved = true
        } catch {
            pendingSaved = false
            finishMessage = "Oyun kaydı diske yazılamadı. Gönderim yeniden denenecek; uygulamayı açık tut."
        }
    }

    func retryFinishes() {
        guard !demo, finishTask == nil, pendingLoaded, !pending.isEmpty else { return }
        submitting = true
        finishTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.submitting = false; self.finishTask = nil }
            var attempted: Set<String> = []
            while !Task.isCancelled, let entry = self.pending.first(where: { !attempted.contains($0.id) }) {
                attempted.insert(entry.id)
                let submitted = await self.uploadFinish(entry)
                if submitted { await self.onFinishSubmitted?(entry.id) }
                if self.match?.matchId == entry.id, self.presented { self.pollResult() }
            }
        }
    }

    private func uploadFinish(_ entry: PendingMatchFinish) async -> Bool {
        let end = ContinuousClock.now.advanced(by: .seconds(120))
        var delay = 2
        while !Task.isCancelled, ContinuousClock.now < end {
            savePending()
            do {
                let response = try await api.finish(entry)
                if match?.matchId == entry.id {
                    finishMessage = response.accepted ? "Oyun kaydın onaylandı." : rejectionMessage(response.reason)
                }
                removeFinish(entry.id)
                return true
            } catch {
                guard !Task.isCancelled else { return false }
                if let error = error as? MultiplayerError, !error.retryable {
                    if match?.matchId == entry.id { finishMessage = error.message }
                    if case .response = error {
                        removeFinish(entry.id)
                        return true
                    }
                    return false
                }
                if match?.matchId == entry.id {
                    finishMessage = pendingSaved
                        ? "Bağlantı bekleniyor. Oyun kaydın saklandı; gönderim yeniden deneniyor."
                        : "Bağlantı bekleniyor. Oyun kaydı diske yazılamadı; uygulamayı açık tut."
                }
                let next = min(ContinuousClock.now.advanced(by: .seconds(delay)), end)
                do { try await ContinuousClock().sleep(until: next) } catch { return false }
                delay = min(delay * 2, 30)
            }
        }
        if match?.matchId == entry.id {
            finishMessage = pendingSaved
                ? "Oyun kaydın saklandı. Bağlantı gelince yeniden gönderebilirsin."
                : "Oyun kaydı diske yazılamadı. Uygulamayı kapatmadan yeniden göndermeyi dene."
        }
        return false
    }

    private func removeFinish(_ id: String) {
        let updated = pending.filter { $0.id != id }
        do {
            try LocalFiles.write(updated, to: "pending-matches.json")
            pending = updated
        } catch {
            pending = updated
            finishMessage = "Gönderim tamamlandı, yerel kayıt güncellenemedi."
        }
    }

    private func rejectionMessage(_ reason: String?) -> String {
        if reason == "lists" { return "Kelime listesi değişti. Uygulamayı güncelle. Bu yarıştaki puanın 0." }
        if reason == "closed" { return "Yarış daha önce sonuçlandı." }
        return "Oyun kaydı doğrulanamadı. Bu yarıştaki puanın 0."
    }
}
