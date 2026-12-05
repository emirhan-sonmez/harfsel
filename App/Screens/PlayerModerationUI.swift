import SwiftUI

@MainActor
struct PlayerModerationActions: View {
    let target: ReportTarget
    let onReport: (ReportTarget) -> Void
    @Environment(ModerationStore.self) private var moderation

    var body: some View {
        Button(role: .destructive) {
            onReport(target)
        } label: {
            Label("Bildir", systemImage: "flag")
        }
        if let playerId = target.playerId {
            if moderation.isBlocked(playerId: playerId) {
                Button {
                    moderation.unblock(playerId: playerId)
                } label: {
                    Label("Engeli kaldır", systemImage: "hand.raised")
                }
            } else {
                Button(role: .destructive) {
                    moderation.block(playerId: playerId)
                } label: {
                    Label("Engelle", systemImage: "hand.raised.slash")
                }
            }
        }
    }
}

@MainActor
struct PlayerReportModifier: ViewModifier {
    @Binding var target: ReportTarget?
    @State private var resultMessage: String?
    @Environment(ModerationStore.self) private var moderation

    func body(content: Content) -> some View {
        content
            .confirmationDialog(
                "Bu takma adı bildir",
                isPresented: Binding(get: { target != nil }, set: { if !$0 { target = nil } }),
                titleVisibility: .visible,
                presenting: target
            ) { selected in
                ForEach(ReportReason.allCases) { reason in
                    Button(reason.rawValue, role: .destructive) {
                        target = nil
                        Task { @MainActor in
                            resultMessage = await moderation.report(selected, reason: reason)
                        }
                    }
                }
                Button("Vazgeç", role: .cancel) { target = nil }
            } message: { _ in
                Text("Bildirim nedenini seç.")
            }
            .alert(
                "Bildirim",
                isPresented: Binding(get: { resultMessage != nil }, set: { if !$0 { resultMessage = nil } })
            ) {
                Button("Tamam") { resultMessage = nil }
            } message: {
                Text(resultMessage ?? "")
            }
    }
}

extension View {
    @MainActor
    func playerReportDialog(target: Binding<ReportTarget?>) -> some View {
        modifier(PlayerReportModifier(target: target))
    }
}
