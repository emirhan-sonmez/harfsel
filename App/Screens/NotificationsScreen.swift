import SwiftUI

@MainActor
private enum NotificationTimeFormat {
    static let relative: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale(identifier: "tr_TR")
        formatter.unitsStyle = .short
        return formatter
    }()

    static let detailed: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "tr_TR")
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    static func relativeText(for date: Date, reference: Date = Date()) -> String {
        if abs(reference.timeIntervalSince(date)) < 60 { return "Az önce" }
        return relative.localizedString(for: date, relativeTo: reference)
    }
}

@MainActor
struct NotificationsBell: View {
    let unread: Int

    var body: some View {
        NavigationLink(value: AppRoute.notifications) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: unread > 0 ? "bell.badge" : "bell")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(unread > 0 ? Palette.iris : Color.primary)
                    .frame(width: 44, height: 44)
                    .background(Palette.iris.opacity(0.10), in: Circle())
                if unread > 0 {
                    Text(unread > 99 ? "99+" : "\(unread)")
                        .font(.caption2.bold()).monospacedDigit()
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 5).padding(.vertical, 2)
                        .background(Palette.iris, in: Capsule())
                        .offset(x: 4, y: -4)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(unread > 0 ? "Bildirimler, \(unread) okunmamış" : "Bildirimler")
    }
}

@MainActor
struct NotificationsScreen: View {
    let model: AppModel
    private var store: NotificationsStore { model.notifications }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if store.loading && store.items.isEmpty {
                    ProgressView("Bildirimler yükleniyor")
                        .padding(.top, 48)
                } else if store.items.isEmpty {
                    Surface {
                        VStack(spacing: 12) {
                            Image(systemName: "bell.slash")
                                .font(.system(size: 40, weight: .light))
                                .foregroundStyle(Color.secondary)
                            Text("Henüz bildirim yok")
                                .font(.headline)
                            Text("Tamamlanan yarışların sonuçları burada görünür.")
                                .font(.subheadline).foregroundStyle(Color.secondary)
                                .multilineTextAlignment(.center)
                            if let message = store.message {
                                Text(message)
                                    .font(.footnote).foregroundStyle(Color.secondary)
                                    .multilineTextAlignment(.center)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                    }
                    .padding(.top, 24)
                } else {
                    LazyVStack(spacing: 14) {
                        ForEach(store.items) { item in
                            NavigationLink(value: AppRoute.notification(item.id)) {
                                NotificationRow(item: item)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: 660)
            .frame(maxWidth: .infinity)
        }
        .background { AppBackground() }
        .navigationTitle("Bildirimler")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if store.unread > 0 {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Tümünü okundu say") {
                        Task { await store.markAllRead() }
                    }
                    .font(.subheadline)
                }
            }
        }
        .refreshable { await store.refresh() }
        .task { await store.refresh() }
    }
}

@MainActor
private struct NotificationRow: View {
    let item: InboxNotification
    @Environment(\.colorScheme) private var scheme

    private var payload: MatchResultNotification { item.payload }
    private var relativeTime: String { NotificationTimeFormat.relativeText(for: item.createdDate) }
    private var opponentsText: String { payload.opponentNames.joined(separator: ", ") }

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack(alignment: .topLeading) {
                Image(systemName: payload.rank == 1 ? "trophy.fill" : "medal.fill")
                    .font(.title2)
                    .foregroundStyle(payload.rank == 1 ? Palette.saffron : Palette.iris)
                    .frame(width: 36, height: 36)
                    .background((payload.rank == 1 ? Palette.saffron : Palette.iris).opacity(0.14), in: Circle())
                if item.isUnread {
                    Circle()
                        .fill(Palette.iris)
                        .frame(width: 10, height: 10)
                        .offset(x: -2, y: -2)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(payload.summaryLine)
                    .font(.subheadline.weight(item.isUnread ? .bold : .semibold))
                    .foregroundStyle(Color.primary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if !opponentsText.isEmpty {
                    Text("Rakipler: \(opponentsText)")
                        .font(.footnote).foregroundStyle(Color.secondary)
                        .lineLimit(2)
                }
                Text(relativeTime)
                    .font(.caption).foregroundStyle(Color.secondary)
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.secondary)
                .padding(.top, 4)
        }
        .padding(16)
        .background(Palette.surface(scheme), in: RoundedRectangle(cornerRadius: 20))
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .strokeBorder(item.isUnread ? Palette.iris.opacity(0.35) : Color.primary.opacity(0.05), lineWidth: item.isUnread ? 1.5 : 1)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(item.isUnread ? "Okunmamış, " : "")\(payload.summaryLine), rakipler \(opponentsText), \(relativeTime)")
    }
}

@MainActor
struct NotificationDetailScreen: View {
    let id: String
    let model: AppModel

    private var item: InboxNotification? { model.notifications.item(id: id) }

    var body: some View {
        ScrollView {
            if let item {
                let payload = item.payload
                VStack(spacing: 24) {
                    Image(systemName: payload.rank == 1 ? "trophy.fill" : "flag.checkered")
                        .font(.system(size: 56, weight: .light))
                        .foregroundStyle(Palette.saffron)
                        .padding(.top, 12)
                    Eyebrow(text: "YARIŞ TAMAMLANDI")
                    Text(payload.rank == 1 ? "Zirve senin!" : "\(payload.rank). oldun")
                        .font(.largeTitle.bold()).multilineTextAlignment(.center)
                    Text(NotificationTimeFormat.detailed.string(from: item.createdDate))
                        .font(.footnote).foregroundStyle(Color.secondary)
                    if !payload.matchStandings.isEmpty {
                        MatchPodium(standings: payload.matchStandings, you: payload.youSlot, forfeited: false)
                    }
                    MatchRewardCard(
                        trophies: payload.trophies,
                        displayedTrophies: payload.trophies,
                        trophiesDelta: payload.trophiesDelta,
                        coinsDelta: payload.coinsDelta,
                        totalCoins: payload.coins,
                        league: payload.league
                    )
                }
                .padding(24)
                .frame(maxWidth: 700)
                .frame(maxWidth: .infinity)
            } else {
                Surface {
                    Text("Bildirim bulunamadı.")
                        .font(.subheadline).foregroundStyle(Color.secondary)
                        .frame(maxWidth: .infinity)
                }
                .padding(24)
            }
        }
        .background { AppBackground() }
        .navigationTitle("Yarış sonucu")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: id) {
            await model.notifications.markRead(id: id)
        }
    }
}

@MainActor
struct NotificationBanner: View {
    let item: InboxNotification
    let onTap: () -> Void
    let onDismiss: () -> Void

    private var payload: MatchResultNotification { item.payload }

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                Image(systemName: payload.rank == 1 ? "trophy.fill" : "bell.badge.fill")
                    .font(.title3)
                    .foregroundStyle(payload.rank == 1 ? Palette.saffron : Palette.iris)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Yarış sonucu · \(payload.rank). oldun")
                        .font(.subheadline.bold())
                        .foregroundStyle(Color.primary)
                    Text("\(payload.score.trFormatted) puan · \(MatchResultNotification.signed(payload.trophiesDelta)) kupa · \(MatchResultNotification.signed(payload.coinsDelta)) sikke")
                        .font(.caption)
                        .foregroundStyle(Color.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.secondary)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Palette.iris.opacity(0.25)))
            .shadow(color: Color.black.opacity(0.12), radius: 10, y: 4)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16).padding(.top, 8)
        .frame(maxWidth: 520)
        .accessibilityLabel("Yeni bildirim: \(payload.summaryLine). Açmak için dokun.")
        .simultaneousGesture(DragGesture(minimumDistance: 20).onEnded { value in
            if value.translation.height < -20 { onDismiss() }
        })
    }
}
