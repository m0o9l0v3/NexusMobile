import MapKit
import SwiftUI

/// マップタブ。Figma `2539:12365`（通常）/ `2563:1628`・`2575:2019`（検索）/ `2639:1550`（地点詳細）。
///
/// 地図そのものは `MapSurfaceProvider` へ注入する。接続先が設定されていれば、
/// 公開された bundle を MapKit で描く（#26）。未設定なら未提供プレースホルダ。
struct MapRootView: View {
    @Environment(\.appRouteRequestHandler) private var routeRequestHandler

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var routeCameraFitRevision = 0
    @State private var availableHeight: CGFloat = 0
    @State private var searchHeight: CGFloat = 0
    @State private var summaryHeight: CGFloat = 0
    /// 地図に触ったときに経路の要約を1行の帯に畳む（#269）。新しい経路になると開き直す。
    @State private var isRouteSummaryCollapsed = false
    /// 経路を案内している間はタブバーを隠し、地図と経路のカードに画面を使う（#269、Apple の「マップ」の案内中にならう）。
    /// 案内を終えると戻す。出し入れはアニメーションで行う。
    @State private var hidesTabBar = false
    /// 案内を続けたまま通常の地図に戻している（#269）。経路のカードを隠してタブバーを戻し、
    /// 上に「案内中」の帯を出す。帯の「経路へ戻る」で案内の画面に戻る。新しい経路・案内の終了で解く。
    @State private var isGuidanceMinimized = false
    /// 地図のコンパスと縮尺を、地図の外（検索欄の下）に置くための scope（#274）。
    @Namespace private var mapControlsScope

    private var showsGuidanceScreen: Bool {
        routeStore.activeRoute != nil && !isGuidanceMinimized
    }

    private var reservesMapSpace: Bool {
        showsGuidanceScreen && store.detailState == .none
    }

    private var hasBottomCard: Bool {
        !store.isSearchActive && (store.detailState != .none || showsGuidanceScreen)
    }

    private var maximumSummaryHeight: CGFloat? {
        guard availableHeight > 0 else { return nil }
        let fraction = typeSize >= .accessibility4 ? 0.35 : 0.48
        return max(0, availableHeight - searchHeight) * fraction
    }

    private var maximumDetailHeight: CGFloat? {
        guard typeSize.isAccessibilitySize, availableHeight > 0 else { return nil }
        return MapCardLayout.maximumCardHeight(
            availableHeight: availableHeight, searchHeight: searchHeight, showsMap: currentLocation?.isMapShown == true
        )
    }

    @Bindable var store: MapStore
    @Bindable var searchStore: SearchStore
    let routeStore: RouteRequestStore
    let surface: MapSurfaceProvider
    /// 現在地（#29）。nil なら現在地ボタンを出さない（プレビューなど）。
    var currentLocation: CurrentLocationStore?
    var routeOriginStore: ManualRouteOriginStore? = nil

    private var configuredOriginStore: ManualRouteOriginStore? {
        routeOriginStore?.isConfigured == true ? routeOriginStore : nil
    }

    var body: some View {
        VStack(spacing: NexusTheme.spacing12) {
            searchPanel
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { searchHeight = $0 }
                .accessibilitySortPriority(100)

            if let outcome = visibleOutcome {
                routeNotice(for: outcome)
                    .accessibilitySortPriority(90)
            }

            if let route = routeStore.activeRoute, store.detailState != .none || isGuidanceMinimized {
                ActiveRouteBannerView(route: route) {
                    isGuidanceMinimized = false
                    store.dismissDetailForRoute()
                    routeCameraFitRevision += 1
                }
                .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                .accessibilitySortPriority(85)
            }

            if let currentLocation, currentLocation.showsOffCampusNotice, !store.isSearchActive {
                OffCampusNoticeView {
                    currentLocation.returnToCampus()
                }
                .accessibilitySortPriority(85)
                .transition(.opacity)
            }

            // 縦の Spacer は幅を持たないため、右端に置けるよう横いっぱいに広げる。
            Spacer(minLength: 0)
                .frame(maxWidth: .infinity)
                .overlay(alignment: .topTrailing) { mapControls }
                .accessibilitySortPriority(75)

            // 地図（MapKit の描画面）が出ているときだけ。地図データが無い未提供の表示には出さない。
            if let currentLocation, currentLocation.isMapShown {
                HStack {
                    Spacer(minLength: 0)
                    CurrentLocationButton(store: currentLocation)
                }
                .accessibilitySortPriority(70)
            }

            // 検索欄を開いている間は下部のカードを出さない（検索欄と重ねない、#269）。閉じると元に戻る。
            if !store.isSearchActive {
                detailContent
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                        // 地図の余白もカードと同じばねで動かし、地図が跳ばないようにする（#269）。
                        // 案内の画面の経路パネルは、落ち着いた高さを `onSettledHeightChange` で受け取る。
                        // 引いている途中の高さで余白を変えると、地図が動いて下が黒く抜けるため（#269）。
                        guard !(showsGuidanceScreen && store.detailState == .none) else { return }
                        setMapBottomInset(height)
                    }
                    .accessibilitySortPriority(80)
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, NexusTheme.spacing16)
        .padding(.top, NexusTheme.spacing4)
        .padding(.bottom, NexusTheme.spacing16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: currentLocation?.showsOffCampusNotice)
        .animation(reduceMotion ? nil : NexusTheme.panelSpring, value: isRouteSummaryCollapsed)
        .animation(reduceMotion ? nil : NexusTheme.panelSpring, value: detailCardKey)
        .animation(reduceMotion ? nil : NexusTheme.panelSpring, value: routeStore.activeRoute?.requestID)
        .animation(reduceMotion ? nil : NexusTheme.panelSpring, value: isGuidanceMinimized)
        .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: store.isSearchActive)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { availableHeight = $0 }
        // 前面で確定した寸法を背面の地図にだけ渡す。地図の余白は前面の計測に参加しない。
        .background {
            surface.makeSurface(store.surfaceContext(activeRoute: routeStore.activeRoute, routeCameraFitRevision: routeCameraFitRevision,
                                                     isRouteMinimized: isGuidanceMinimized))
                .environment(\.mapSpotSelectionHandler) { spotID in
                    Task { await store.selectOnMap(spotID) }
                }
                .environment(\.mapContentRetryHandler) {
                    await store.mapContentRetried()
                }
                .environment(\.mapBackgroundInteractionHandler) { interaction in
                    handleMapBackgroundInteraction(interaction)
                }
                .environment(\.mapIsCoveredByPanel, store.isSearchActive)
                .environment(\.mapControlsScope, mapControlsScope)
                .environment(currentLocation)
                .environment(\.mapOverlayInsets, EdgeInsets(
                    top: reservesMapSpace ? searchHeight + NexusTheme.spacing8 : 0,
                    leading: 0,
                    bottom: MapCardLayout.bottomInset(hasCard: hasBottomCard, cardHeight: summaryHeight,
                                                      availableHeight: availableHeight, searchHeight: searchHeight),
                    trailing: 0
                ))
                .accessibilitySortPriority(10)
        }
        // 背面の地図と前面のコンパス・縮尺を結ぶ（#274）。
        .mapScope(mapControlsScope)
        .task { await store.loadSavedMetadata() }
        .onChange(of: routeStore.activeRoute?.requestID) {
            isRouteSummaryCollapsed = false
            isGuidanceMinimized = false
            if let route = routeStore.activeRoute {
                store.dismissDetailForRoute()
                AccessibilityNotification.Announcement(RouteAccessibilityText.started(route)).post()
            }
        }
        .onChange(of: routeStore.outcomeRevision) {
            if let outcome = routeStore.lastOutcome, let announcement = RouteAccessibilityText.announcement(for: outcome) {
                AccessibilityNotification.Announcement(announcement).post()
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(hidesTabBar ? .hidden : .visible, for: .tabBar)
        .onChange(of: showsGuidanceScreen, initial: true) { _, isGuiding in
            withAnimation(reduceMotion ? nil : NexusTheme.panelSpring) {
                hidesTabBar = isGuiding
            }
        }
        .modifier(CurrentLocationFlowModifier(store: currentLocation))
        .sheet(item: Binding(get: { routeOriginStore?.session }, set: { session in
            if session == nil { routeOriginStore?.cancelSelection() }
        })) { _ in
            if let routeOriginStore {
                ManualRouteOriginSheetView(store: routeOriginStore, recoverExpired: store.recoverExpiredSnapshot)
                    .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.medium, .large])
            }
        }
    }

    /// 縮尺の幅の上限（#274）。MapScaleView は与えた幅いっぱいに伸びる。
    private static let mapScaleMaxWidth: CGFloat = 160

    /// 地図のコンパスと縮尺（#274）。MapKit の既定の位置（右上・左上）では検索欄の下に入るため、
    /// 検索欄・通知の下の空き（`Spacer`）の右上に縦に並べる。下部のカードと現在地ボタンはこの空きの下にある。
    /// - コンパスは、国土地理院の出典が現在地ボタンのために空けている右の列に入るため、出典と重ならない。
    /// - 縮尺は右の列より幅を取る（MapKit が字の分の幅を保ち、狭い枠でははみ出す）。AX の大きな文字では
    ///   出典が何行にもなって空きの左側まで上がってくるため、縮尺は出さない（重ねるより出さないほうを選ぶ）。
    /// - 空きが足りないとき（AX の大きな文字で通知やカードが高いとき）は、どちらも出さない。
    /// - 検索欄を開いて地図が覆われている間も出さない（出典と同じ）。
    /// どちらも MapKit の部品で、回転したとき・拡大縮小している間だけ現れる。
    @ViewBuilder
    private var mapControls: some View {
        if !store.isSearchActive {
            ViewThatFits(in: .vertical) {
                VStack(alignment: .trailing, spacing: NexusTheme.spacing8) {
                    MapCompass(scope: mapControlsScope)
                    if !typeSize.isAccessibilitySize {
                        // `anchorEdge: .trailing` は枠の左外へ描かれたため、既定（枠の左端から描く）にする。
                        // 右端の「250 m」などの字は枠の右へ少しはみ出すため、その分を右に空ける。
                        MapScaleView(scope: mapControlsScope)
                            .frame(maxWidth: Self.mapScaleMaxWidth)
                            .padding(.trailing, NexusTheme.spacing16)
                    }
                }
                .padding(.top, NexusTheme.spacing8)
                Color.clear.frame(width: 0, height: 0)
            }
        }
    }

    private var searchPanel: some View {
        VStack(spacing: NexusTheme.spacing8) {
            if let metadata = store.savedMetadata ?? routeStore.activeDestination?.savedMetadata {
                if routeStore.activeRoute == nil {
                    SavedContentBannerView(metadata: metadata)
                } else {
                    Text(metadata.title)
                        .font(.footnote.weight(.semibold))
                        .padding(NexusTheme.spacing8)
                        .nexusCard()
                }
            }

            MapSearchPanelView(
                store: searchStore,
                isExpanded: $store.isSearchActive,
                onSelect: { summary in
                    Task { await store.select(
                        MapSelection(canonicalSpotID: summary.canonicalSpotID, eventID: nil, origin: .map)
                    ) }
                },
                maxExpandedHeight: availableHeight > 0 ? availableHeight * 0.55 : nil,
                onRetry: retrySearch
            )
        }
    }

    @ViewBuilder
    private func routeNotice(for outcome: RouteRequestOutcome) -> some View {
        let canRetry = outcome.allowsOriginSelectionRetry && routeStore.lastAttemptedDestination != nil
        let retryStore = canRetry ? configuredOriginStore : nil
        let originTitle = outcome == .unavailable(RouteStateMessages.originRequired) ? "出発地を選ぶ" : "出発地を選び直す"
        let action: (() -> Void)? = outcome.isBundleExpired ? {
            Task {
                await store.recoverExpiredSnapshot()
                routeStore.dismissNotice()
            }
        } : retryStore.map { originStore in
            { Task { await originStore.beginOriginRetryForLastAttempt() } }
        }
        let notice = RouteRequestNoticeView(
            outcome: outcome, onDismiss: routeStore.dismissNotice,
            actionTitle: outcome.isBundleExpired ? "再試行" : originTitle, onAction: action
        )
        if typeSize.isAccessibilitySize {
            // 長い理由と再選択ボタンを最後まで読めるよう、地点詳細とは別にスクロールする。
            ScrollView { notice.fixedSize(horizontal: false, vertical: true) }
                .scrollBounceBehavior(.basedOnSize)
                .frame(maxHeight: availableHeight > 0 ? availableHeight * 0.32 : nil)
        } else {
            notice
        }
    }

    private var visibleOutcome: RouteRequestOutcome? {
        if case .accepted(let destination) = routeStore.lastOutcome, destination.resolvedRoute != nil { return nil }
        return routeStore.lastOutcome
    }

    private var detailContent: some View {
        // 下部のカードは下から滑り込み、閉じるときは下へ抜ける（#269）。Group の中の各カードに付く。
        Group {
            switchedDetailContent
        }
        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
    }

    @ViewBuilder
    private var switchedDetailContent: some View {
        switch store.detailState {
        case .none:
            if let route = routeStore.activeRoute, !isGuidanceMinimized {
                // 帯とカードを1枚の面にして、指に追従して開閉する（#269）。
                RouteSummaryPanel(
                    route: route,
                    isCollapsed: isRouteSummaryCollapsed,
                    maximumFullHeight: maximumSummaryHeight,
                    setCollapsed: { isRouteSummaryCollapsed = $0 },
                    onSettledHeightChange: { height in setMapBottomInset(height) },
                    onMinimize: minimizeGuidance
                ) { drag in
                    let summary = RouteSummaryCardView(
                        route: route,
                        savedMetadata: routeStore.activeDestination?.savedMetadata,
                        onEndGuidance: {
                            routeOriginStore?.cancelSelection()
                            routeStore.endGuidance()
                            AccessibilityNotification.Announcement(RouteAccessibilityText.ended).post()
                        },
                        headerDrag: drag,
                        onCollapse: { isRouteSummaryCollapsed = true },
                        drawsBackground: false,
                        onMinimize: minimizeGuidance
                    )
                    // 上限の高さに収まれば自然な高さ、収まらなければ中でスクロールする。
                    // 差し替えずに同じ面の高さを変えるので、ステップを開いても途切れない（#269）。
                    RouteFittingScrollView(maxHeight: maximumSummaryHeight) { summary }
                }
            }

        case .loading(let canonicalSpotID):
            HStack(spacing: NexusTheme.spacing12) {
                ProgressView()
                Text("地点情報を読み込み中")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(NexusTheme.spacing20)
            .nexusGlassCard()
            .accessibilityElement(children: .combine)
            .accessibilityLabel("地点情報を読み込み中、\(canonicalSpotID.rawValue)")

        case .loaded(let presentation):
            SpotDetailCardView(
                presentation: presentation,
                savedMetadata: nil,
                onRequestRoute: { previewRoute(to: .init(summary: presentation.summary)) },
                onRequestVenueRoute: { previewRoute(to: .init(id: $0.canonicalSpotID, displayName: $0.name)) },
                onChooseOrigin: configuredOriginStore.map { originStore in
                    { Task { await originStore.beginSelection(for: presentation.summary.canonicalSpotID, from: .map) } }
                },
                onDismiss: dismissDetail
            )
            .frame(maxHeight: maximumDetailHeight)

        case .saved(let presentation, let metadata):
            SpotDetailCardView(
                presentation: presentation,
                savedMetadata: metadata,
                onRequestRoute: { previewRoute(to: .init(summary: presentation.summary)) },
                onRequestVenueRoute: { previewRoute(to: .init(id: $0.canonicalSpotID, displayName: $0.name)) },
                onChooseOrigin: configuredOriginStore.map { originStore in
                    { Task { await originStore.beginSelection(for: presentation.summary.canonicalSpotID, from: .map) } }
                },
                onDismiss: dismissDetail
            )
            .frame(maxHeight: maximumDetailHeight)

        case .unknown(let canonicalSpotID):
            // 未知IDを受付など別地点へ置換しない。状態をそのまま示す。
            dismissibleStatus(
                message: NexusStateMessage(
                    title: "この地点は掲載されていません",
                    detail: "指定された地点ID「\(canonicalSpotID.rawValue)」は公開データに存在しません。別の地点へは切り替えません。",
                    systemImageName: "mappin.slash"
                )
            )

        case .failed(_, let message):
            dismissibleStatus(message: message) {
                Task { await store.retryDetail() }
            }
        }
    }

    /// 下部のカードの種類と地点。変わったときにカードの出し入れをアニメーションにする。
    private var detailCardKey: String {
        switch store.detailState {
        case .none: return showsGuidanceScreen ? "route" : "none"
        case .loading(let id): return "loading:\(id.rawValue)"
        case .loaded(let p), .saved(let p, _): return "detail:\(p.summary.canonicalSpotID.rawValue)"
        case .unknown(let id): return "unknown:\(id.rawValue)"
        case .failed(let id, _): return "failed:\(id.rawValue)"
        }
    }

    private func retrySearch() async {
        let couldAdvance = store.canAdvanceSnapshot
        await searchStore.retry()
        // MapStore で再試行完了時にも確認し、途中で始まったプレビューや案内の版を保つ。
        if couldAdvance {
            await store.mapContentRetried()
        }
    }

    private func dismissibleStatus(message: NexusStateMessage, onRetry: (() -> Void)? = nil) -> some View {
        let body = VStack(alignment: .leading, spacing: NexusTheme.spacing12) {
            Text(message.title)
                .font(.headline)
            if let detail = message.detail {
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(Color(.secondaryLabel))
            }
            if let onRetry {
                Button("再試行", action: onRetry)
                    .nexusCardButton()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)

        return VStack(spacing: NexusTheme.spacing12) {
            HStack {
                Image(systemName: message.systemImageName)
                    .font(.title2)
                    .foregroundStyle(Color(.secondaryLabel))
                    .accessibilityHidden(true)
                Spacer()
                Button(action: dismissDetail) {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color(.secondaryLabel))
                        .frame(width: NexusTheme.minimumTapTarget, height: NexusTheme.minimumTapTarget)
                        .contentShape(Circle())
                }
                .buttonStyle(.nexusPressableCircle)
                .accessibilityLabel("地点詳細を閉じる")
            }

            ViewThatFits(in: .vertical) {
                body
                ScrollView { body }
                    .scrollBounceBehavior(.basedOnSize)
            }
        }
        .padding(NexusTheme.spacing20)
        .nexusGlassCard()
    }

    /// 地図そのものへの操作（#269）。検索欄を閉じ、カードを畳む・閉じて、地図を動かしやすくする。
    /// - 検索欄を開いていれば閉じる（ほかは変えない）。
    /// - 地点詳細が出ていて何もない所をタップしたら、選択を外して閉じる（案内中は経路の要約へ戻る）。
    /// - 経路の要約が出ていれば、タップでも地図を動かしても1行の帯に畳む。
    private func handleMapBackgroundInteraction(_ interaction: MapBackgroundInteraction) {
        if store.isSearchActive {
            store.isSearchActive = false
            searchStore.endEditing()
            return
        }
        if interaction == .tapOutsideSpots, store.detailState != .none {
            dismissDetail()
            return
        }
        if showsGuidanceScreen, store.detailState == .none, !isRouteSummaryCollapsed {
            isRouteSummaryCollapsed = true
        }
    }

    /// 地図の下の余白（カードの高さ）を変える。アニメーションを付けない（#269）。
    /// 余白をアニメーションで変えると、MapKit の地図が途中の大きさを経て下の方が描かれず、
    /// 黒く（ライトでは白く）抜ける。カードの動きはカード側のばねで見せ、地図は一度で合わせる。
    private func setMapBottomInset(_ height: CGFloat) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { summaryHeight = height }
    }

    /// 案内を続けたまま通常の地図に戻る（#269）。
    private func minimizeGuidance() {
        withAnimation(reduceMotion ? nil : NexusTheme.panelSpring) {
            isGuidanceMinimized = true
        }
        AccessibilityNotification.Announcement("案内を続けたまま地図に戻りました。上の「経路へ戻る」で案内に戻れます。").post()
    }

    private func dismissDetail() {
        if routeStore.activeRoute != nil {
            store.dismissDetailForRoute()
        } else {
            Task { await store.clearSelection() }
        }
    }

    private func previewRoute(to target: RoutePreviewTarget) {
        routeRequestHandler(.routePreview(target))
    }
}

extension EnvironmentValues {
    /// MapKit の出典・Legal・カメラに必要な余白。未提供などの状態表示は自身の余白を使う。
    @Entry var mapOverlayInsets = EdgeInsets()
    /// 地図のコンパス・縮尺を地図の外に置くための scope（#274）。nil なら MapKit の既定の位置に出す。
    @Entry var mapControlsScope: Namespace.ID? = nil
}

enum MapCardLayout {
    /// 検索欄の下に現在地ボタンと出典・Legal が並ぶ高さを残す。
    private static let mapClearance: CGFloat = 88

    static func maximumCardHeight(availableHeight: CGFloat, searchHeight: CGFloat, showsMap: Bool) -> CGFloat {
        // 未提供画面には地図の操作・出典がないため、その分を AX の地点詳細に使える。
        let clearance = showsMap ? mapClearance : 0
        return max(0, availableHeight - searchHeight - clearance - NexusTheme.spacing16)
    }

    static func bottomInset(hasCard: Bool, cardHeight: CGFloat, availableHeight: CGFloat, searchHeight: CGFloat) -> CGFloat {
        guard hasCard, availableHeight > 0 else { return 0 }
        return min(max(0, cardHeight) + NexusTheme.spacing16,
                   max(0, availableHeight - searchHeight - mapClearance))
    }
}

/// 現在地の権限フロー（#25 の説明シート・理由の表示）を Map に付け、権限の変化と構外の知らせを受け取る。
private struct CurrentLocationFlowModifier: ViewModifier {
    let store: CurrentLocationStore?

    func body(content: Content) -> some View {
        if let store {
            content
                .locationPermissionFlow(store.permission)
                // 位置情報オフ（#31）を現在地ボタンに出すため、Map を開いたら設定を読む。
                // 読むだけで、アプリの説明も OS のダイアログも出さない（#25 の決定 A）。
                .task { await store.permission.refresh() }
                .onChange(of: store.permission.state) { _, state in
                    store.permissionStateChanged(state)
                }
                // 「構内から離れています」が出たことを VoiceOver に伝える。
                .onChange(of: store.showsOffCampusNotice) { _, shows in
                    if shows {
                        AccessibilityNotification.Announcement(CurrentLocationAccessibilityText.offCampusTitle).post()
                    }
                }
        } else {
            content
        }
    }
}
