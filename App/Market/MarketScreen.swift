import SwiftUI

@MainActor
struct MarketScreen: View {
    let store: MarketStore
    @State var selection: MarketKind = .tiles
    @State private var purchase: MarketItem?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    VStack(alignment: .leading, spacing: 6) {
                        Eyebrow(text: "OYNA · KAZAN · KENDİNİ YANSIT")
                        Label("\(store.coins.trFormatted) sikke", systemImage: "circle.circle.fill")
                            .font(.title2.bold())
                            .contentTransition(.numericText(value: Double(store.coins)))
                            .animation(reduceMotion || scenePhase != .active ? nil : .easeOut(duration: 0.35), value: store.coins)
                    }
                    Spacer(minLength: 0)
                    if store.loading || store.busy { ProgressView().accessibilityLabel("Çarşı güncelleniyor") }
                }
                Text("Her şey tarzın için. Sikkeler yalnızca oynayarak kazanılır.")
                    .font(.subheadline).foregroundStyle(Color.secondary)
                ScrollViewReader { reader in
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(MarketKind.allCases) { kind in
                                Button { selection = kind } label: {
                                    Text(kind.title).font(.subheadline.bold()).padding(.horizontal, 14)
                                        .frame(minHeight: 44)
                                        .background(selection == kind ? Palette.iris.opacity(0.18) : Color.primary.opacity(0.05), in: Capsule())
                                }
                                .buttonStyle(.plain)
                                .id(kind)
                                .accessibilityAddTraits(selection == kind ? .isSelected : [])
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    .accessibilityLabel("Çarşı kategorileri")
                    .onAppear { reader.scrollTo(selection, anchor: .center) }
                }

                if store.offline {
                    Label("Çevrimdışı · Ürünlere göz atabilirsin. Satın almak ve kullanmak için bağlantı gerekli.", systemImage: "wifi.slash")
                        .font(.footnote)
                }
                if let message = store.message { Text(message).font(.footnote).accessibilityAddTraits(.updatesFrequently) }
                if let message = store.storageMessage { Text(message).font(.footnote) }
                if store.offline || store.message != nil {
                    Button("Yeniden dene") { Task { await store.refresh() } }.disabled(store.loading || store.busy)
                }
                Text(selection.title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 290 : 155), spacing: 12)], spacing: 12) {
                    ForEach(store.items.filter { $0.kind == selection }) { item in
                        MarketItemCard(item: item, trophies: store.trophies, readOnly: store.readOnly,
                                       affordable: store.coins >= (item.price ?? 0)) {
                            if item.owned { Task { await store.select(item.id) } }
                            else { purchase = item }
                        }
                    }
                }
            }
            .padding(20).frame(maxWidth: 900).frame(maxWidth: .infinity)
        }
        .background { AppBackground() }
        .navigationTitle("Çarşı")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await store.refresh() }
        .task { await store.refresh() }
        .alert("\((purchase?.price ?? 0).trFormatted) sikkeye satın al?", isPresented: Binding(
            get: { purchase != nil }, set: { if !$0 { purchase = nil } }
        ), presenting: purchase) { item in
            Button("Vazgeç", role: .cancel) { purchase = nil }
            Button("Satın al") { Task { await store.buy(item.id) }; purchase = nil }
        } message: { item in
            Text(item.kind == .reaction ? "\(item.title) yarışta kullanıma açılacak." : "\(item.title) satın alındığında kullanılmaya başlanacak.")
        }
    }
}

@MainActor
private struct MarketItemCard: View {
    let item: MarketItem
    let trophies: Int
    let readOnly: Bool
    let affordable: Bool
    let action: () -> Void
    @Environment(\.colorScheme) private var scheme

    private var state: String {
        if item.equipped { return "Kullanılıyor" }
        if item.owned { return "Sahip" }
        if item.leagueTarget != nil { return "🔒 \(item.title)" }
        return "\((item.price ?? 0).trFormatted) sikke"
    }

    private var accessibilityText: String {
        let price = item.leagueTarget == nil ? "\((item.price ?? 0).trFormatted) sikke" : "Lig ödülü"
        return "\(item.title), \(item.kind.title), \(price), \(state)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            MarketPreview(item: item).frame(maxWidth: .infinity).frame(height: 94)
            Text(item.title).font(.headline).fixedSize(horizontal: false, vertical: true)
            if let target = item.leagueTarget, !item.owned {
                Text(state).font(.subheadline)
                ProgressView(value: Double(min(trophies, target)), total: Double(target))
                    .accessibilityLabel("\(item.title) ilerlemesi")
                    .accessibilityValue("\(trophies) / \(target) kupa")
                Text("\(max(0, target - trophies)) kupa kaldı")
                    .font(.caption).foregroundStyle(Color.secondary)
            } else {
                Button(action: action) {
                    HStack(spacing: 4) {
                        if item.equipped { Image(systemName: "checkmark.circle.fill") }
                        Text(state)
                    }
                    .font(.subheadline.bold())
                    .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .disabled(readOnly || item.equipped || (item.kind == .reaction && item.owned) || (!item.owned && !affordable))
                .accessibilityLabel(accessibilityText)
                .accessibilityHint(item.owned ? "Kullanmak için dokun" : affordable ? "Satın alma onayını açar" : "Yeterli sikken yok")
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Palette.surface(scheme), in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(item.equipped ? Palette.iris : Color.primary.opacity(0.08)))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilityText)
    }
}
