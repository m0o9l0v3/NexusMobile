import SwiftUI

extension View {
    func routePreviewSheet(model: AppShellModel) -> some View {
        let store = model.routeStore
        return sheet(item: Binding(get: { store.previewSession }, set: { session in
            if session == nil { store.dismissPreview() }
        })) { session in
            RoutePreviewSheet(session: session, store: store, currentLocation: model.currentLocation,
                              originStore: model.routeOriginStore, coordinator: model.coordinator())
                .presentationDragIndicator(.visible)
                .nexusSheetBackground()
                .presentationBackgroundInteraction(.disabled)
                .presentationContentInteraction(.scrolls)
        }
    }
}

private struct RoutePreviewSheet: View {
    let session: RouteRequestStore.PreviewSession
    let store: RouteRequestStore
    let currentLocation: CurrentLocationStore
    let originStore: ManualRouteOriginStore
    let coordinator: AppRouteCoordinator

    @Environment(\.dismiss) private var dismiss
    @AccessibilityFocusState(for: .voiceOver) private var isTitleFocused: Bool
    /// 位置情報をまだ尋ねていない（「後で」を含む）とき、経路の前にアプリの説明をシートの中に出す
    /// （2026-12-12 オーナー決定）。答えを待ってから、現在地を出発地にして経路を読む。
    @State private var isAskingLocation = false
    /// シートを開いたときの準備（`prepare()`）を済ませたか。`Group` に付けた `.task` は、説明と経路の表示が
    /// 切り替わるたびに走り直す。走り直すと「後で」（`.deferred` も説明が要る状態）で説明へ戻ってしまうため、
    /// 1つのシートでは一度だけにする（PR #279 のレビュー）。
    @State private var hasPrepared = false
    /// 経路の要約の高さ。シートをこの高さに合わせる（2026-12-12 オーナー決定でミニ地図を外し、シートを中身の分だけにした）。
    @State private var previewContentHeight: CGFloat?

    private var result: RoutePreview? { store.previewResult }
    private var target: RoutePreviewTarget { result?.target ?? session.target }
    private var permission: LocationPermissionStore { currentLocation.permission }

    var body: some View {
        Group {
            if isAskingLocation {
                LocationPermissionExplanationView(
                    onAllow: { Task { await allowLocation() } },
                    onLater: { continueWithoutLocation() }
                )
            } else {
                previewContent
            }
        }
        .presentationDetents([sheetDetent])
        .task { await prepare() }
    }

    /// 位置情報の説明はこれまでどおり画面の半分。経路の要約は中身の高さに合わせる。
    /// 大きな文字で画面に収まらないときは OS が上限で止め、中身はシートの中でスクロールする。
    private var sheetDetent: PresentationDetent {
        guard !isAskingLocation, let previewContentHeight else { return .medium }
        return .height(previewContentHeight)
    }

    private var previewContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: NexusTheme.spacing12) {
                VStack(alignment: .leading, spacing: NexusTheme.spacing4) {
                    Text(target.displayName)
                        .font(.title3.bold())
                        .accessibilityLabel("経路プレビュー、目的地、\(target.displayName)")
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityFocused($isTitleFocused)

                    if !target.locationText.isEmpty {
                        Text(target.locationText)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if let result {
                    if let saved = result.savedMetadata {
                        SavedContentBannerView(metadata: saved)
                    }
                    if let route = result.destination?.resolvedRoute {
                        routeContent(route)
                    } else if result.outcome.isBundleExpired {
                        NexusStatusView(message: result.statusMessage) {
                            Task {
                                await coordinator.retryRoutePreview(id: session.id, currentFix: await currentLocation.routePreviewFix(),
                                                                    manualOrigin: originStore.selectedOrigin)
                            }
                        }
                    } else {
                        NexusStatusView(message: result.statusMessage)
                    }
                } else {
                    // 経路の要約とほぼ同じ高さにして、読み終えたときにシートの高さが大きく変わらないようにする。
                    ProgressView("経路を確認中")
                        .frame(maxWidth: .infinity, minHeight: 112)
                }

                Button {
                    dismiss()
                } label: {
                    Text("閉じる")
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: NexusTheme.minimumTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
            }
            .padding(.horizontal, NexusTheme.contentPadding)
            .padding(.top, NexusTheme.spacing20)
            .padding(.bottom, NexusTheme.spacing8)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { previewContentHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    // MARK: - 出発地の現在地

    /// シートを開いた。現在地を出発地に使えるよう、必要なら位置情報を尋ねてから経路を読む。
    /// 拒否・機能制限では尋ねず、現在地なしで読む（出発地は手で選んだ地点か正門）。
    private func prepare() async {
        guard !hasPrepared else { return }
        hasPrepared = true
        await permission.refresh()
        guard !Task.isCancelled else { return }
        if permission.state.needsExplanation {
            isAskingLocation = true
            return
        }
        if permission.state == .reducedAccuracy {
            // 「正確な位置情報」がオフ。一時的に正確な位置を使ってよいか OS のダイアログで尋ねる（オーナー決定 1-a）。
            await permission.requestLocation(for: .useAsStartPoint)
            dismissPermissionGuidance()
        }
        await loadPreview()
    }

    private func allowLocation() async {
        await permission.confirmInlineExplanation(for: .useAsStartPoint)
        dismissPermissionGuidance()
        isAskingLocation = false
        await loadPreview()
    }

    private func continueWithoutLocation() {
        permission.deferInlineExplanation()
        isAskingLocation = false
        Task { await loadPreview() }
    }

    /// 使えなかった理由の表示は Map の下に出るため、このシートからの確認では出さない。
    /// シートは現在地なしで、手で選んだ地点か正門から経路を出す。
    private func dismissPermissionGuidance() {
        permission.dismissGuidance()
    }

    private func loadPreview() async {
        isTitleFocused = true
        let fix = await currentLocation.routePreviewFix()
        await coordinator.loadRoutePreview(id: session.id, currentFix: fix, manualOrigin: originStore.selectedOrigin)
    }

    private func routeContent(_ route: ResolvedRoute) -> some View {
        let duration = RouteSummaryFormatter.formatWalkingDuration(seconds: route.totalEstimatedSeconds)
        let distance = RouteSummaryFormatter.formatDistance(meters: route.totalDistanceMeters)

        return VStack(alignment: .leading, spacing: NexusTheme.spacing8) {
            Text("出発地：\(route.origin.label)")
                .font(.footnote)
                .foregroundStyle(.secondary)

            Label("徒歩 \(duration) (\(distance))", systemImage: "figure.walk")
                .font(.subheadline.weight(.semibold))
                .accessibilityLabel("\(RouteAccessibilityText.walkingDuration(route))、\(RouteAccessibilityText.distance(route))")

            Button {
                Task { await coordinator.startPreviewedRoute(id: session.id) }
            } label: {
                Label("案内を開始する", systemImage: "location.fill")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(NexusTheme.onAccent)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(Color.accentColor, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.nexusPressableCapsule)
            .nexusElevation(.level2)
        }
    }
}
