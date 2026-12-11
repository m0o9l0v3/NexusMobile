import MapKit
import SwiftUI

/// SwiftUI の MapKit で構内を描く描画面（M1-5）。
///
/// 建物の形（`MapPolygon`）・ラベル・ピン（`Annotation`）はアプリが持つ座標から描く。
/// Apple の地図タイルは背景にすぎず、通信できずタイルが読めなくても構内の表示は欠けない（#24 で検証）。
/// ズームに応じたピン・地点名の出し分けは `CampusMapZoomPolicy`（#26）。
/// 選んだ地点と所在する建物の強調、その地点へのカメラの移動は `CampusMapFocus`（#28）。
/// ピンを選ぶと `mapSpotSelectionHandler` で Map タブへ伝える（§5.1-3）。建物そのものの地点は、
/// 同じ名前の建物のラベルがあればピンを出さず（#266）、ラベルか建物の形をタップして選ぶ。
/// 経路を表示している間は、選択中の地点以外のピンを出さず、建物のラベルを薄くする（#266）。
/// 現在地の青い点と追従は `CurrentLocationStore`（#29、環境から受け取る）。経路案内中は地図が出たら自動で
/// 取得と追従を始める。利用者が地図を動かすと追従を止める。拡大・縮小だけなら追従を続け、利用者の縮尺を保つ。
/// 地点を選んでカメラを移したときも止める（次の点でカメラを引き戻さない）。
/// 地図を描けないとき（読込中・掲載なし・失敗）の表示は `MapSurfaceStateView`（#31）。
struct MapKitMapSurfaceView: View {
    let content: CampusMapContent
    let context: MapSurfaceContext
    /// 正式な地図データでないときに表示する注記。nil なら出さない。
    let provisionalNotice: String?
    /// 地図の見た目の高さ。本番は `.flat`（改訂4 §6）。`.realistic` は DEBUG の比較用だけ。
    let elevation: MapStyle.Elevation

    @State private var position: MapCameraPosition
    /// 表示中の南北の幅（度）。カメラの移動が終わるたびに更新する。
    @State private var visibleLatitudeDelta: Double?
    /// 最後に止まったカメラ。追従を始めるときに、利用者が動かした位置をそのまま置き直すのに使う。
    @State private var lastCamera: MapCamera?
    /// 表示中のカメラの距離（m）。寄れる限りまで寄ったかを判定するのに使う。
    @State private var cameraDistance: Double?
    /// 経路に合わせたあと、利用者が地図を動かした・拡大縮小したか。動かしたあとは、カードの高さの
    /// 変化などによる自動の合わせ直しをしない（利用者の操作を打ち消さない、PR #270 のレビュー）。
    @State private var userMovedCameraSinceRouteFit = false
    /// 追従中に利用者が地図を操作している。終わるまで次の点でカメラを動かさず、終わったら拡大・縮小か移動かを見分ける。
    @State private var isAdjustingFollowCamera = false
    /// 追従中に利用者が拡大・縮小して選んだ南北の幅。追従が止まる・始まるたびに捨てる。
    @State private var followLatitudeDelta: Double?

    @ScaledMetric(relativeTo: .caption2) private var markerLabelClearance = NexusTheme.spacing12
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.mapOverlayInsets) private var overlayInsets
    @Environment(\.mapControlsScope) private var controlsScope
    @Environment(\.mapSpotSelectionHandler) private var selectSpotHandler
    @Environment(\.mapBackgroundInteractionHandler) private var backgroundInteractionHandler
    @Environment(\.mapIsCoveredByPanel) private var isCoveredByPanel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(CurrentLocationStore.self) private var currentLocation: CurrentLocationStore?

    init(content: CampusMapContent, context: MapSurfaceContext, provisionalNotice: String? = nil) {
        self.init(content: content, context: context, provisionalNotice: provisionalNotice, elevation: CampusMapCameraPolicy.elevation)
    }

    private init(
        content: CampusMapContent,
        context: MapSurfaceContext,
        provisionalNotice: String?,
        elevation: MapStyle.Elevation
    ) {
        self.content = content
        self.context = context
        self.provisionalNotice = provisionalNotice
        self.elevation = elevation
        let position = Self.initialPosition(for: content, route: context.activeRoute)
        _position = State(initialValue: position)
        _visibleLatitudeDelta = State(initialValue: position.region?.span.latitudeDelta)
    }

    private var zoomLevel: CampusMapZoomPolicy.Level {
        guard let policy = CampusMapZoomPolicy(content: content),
              let visibleLatitudeDelta
        else {
            return .detail
        }
        return policy.level(visibleLatitudeDelta: visibleLatitudeDelta, cameraDistance: cameraDistance)
    }

    var body: some View {
        MapReader { proxy in
            map
                .onTapGesture(coordinateSpace: .local) { location in
                    selectBuilding(at: location, proxy: proxy)
                }
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { _ in
            // 折り返しやステップの展開で地図に使える高さが変わったら、両端を収め直す。
            // 利用者が地図を動かしたあと（地図に触って要約を畳んだときなど）は収め直さない。
            // 現在地を追従している間も収め直さない（収め直すと追従が止まる）。
            if emphasizesRoute, context.focusedSpotID == nil, !userMovedCameraSinceRouteFit,
               currentLocation?.isFollowing != true { fitRoute() }
        }
        // AX では大きくなる目的地ラベルの分もカメラの上側に確保する。
        .safeAreaPadding(.top, emphasizesRouteMarkers ? markerLabelClearance : 0)
        .safeAreaInset(edge: .top, spacing: 0) {
            if context.activeRoute != nil, context.focusedSpotID == nil, let provisionalNotice {
                Text(provisionalNotice)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, NexusTheme.spacing8)
                    .multilineTextAlignment(.center)
                    .background(NexusTheme.cardSurface, in: RoundedRectangle(cornerRadius: NexusTheme.spacing8))
            }
        }
        // 地図が見えている間は下部に国土地理院の出典（承認条件(1) の明示字句を含む）を表示する（K-3 §4.2）。
        // 検索欄を開いて地図の大半が覆われている間だけ隠す（#269）。
        // safeAreaInset で配置することで Apple Maps のロゴ・Legal 表記が自動的に本表示の上側へ退避する。
        .safeAreaInset(edge: .bottom, alignment: .leading, spacing: 0) {
            if !isCoveredByPanel {
                MapGSIAttributionView(reservesCurrentLocationButtonSpace: currentLocation != nil)
            }
        }
        .safeAreaPadding(.top, overlayInsets.top)
        .safeAreaPadding(.bottom, overlayInsets.bottom)
    }

    private var map: some View {
        Map(
            position: $position,
            bounds: CampusMapCameraPolicy.cameraBounds,
            interactionModes: CampusMapCameraPolicy.interactionModes,
            scope: controlsScope
        ) {
            // 建物は輪郭線を描かず、半透明の塗りだけにする（改訂4 §6・H-3・H-4 A）。輪郭線は Apple の建物との
            // 数 m のずれを見せてしまう。塗りは通信断でも形が見えるよう常に描く。
#if DEBUG
            // `-NexusMapOfflineLike`：通信断の見え方の近似（Apple の地図を不透明の面で覆う）。DEBUG のみ。
            if Self.coversTilesForOfflineCheck, let cover = content.bounds?.expanded(byMeters: 3000) {
                MapPolygon(coordinates: [
                    CLLocationCoordinate2D(latitude: cover.minLatitude, longitude: cover.minLongitude),
                    CLLocationCoordinate2D(latitude: cover.minLatitude, longitude: cover.maxLongitude),
                    CLLocationCoordinate2D(latitude: cover.maxLatitude, longitude: cover.maxLongitude),
                    CLLocationCoordinate2D(latitude: cover.maxLatitude, longitude: cover.minLongitude),
                ])
                .foregroundStyle(Color(.secondarySystemBackground))
            }
#endif
            let buildingIDsUsingPinNames = pinNamesVisibleOnBuildings
            let labelSpotIDs = spotIDsSelectableByBuildingLabel
            ForEach(content.buildings) { building in
                MapPolygon(building.mkPolygon)
                    .foregroundStyle(
                        building.id == highlightedBuildingID ? NexusTheme.mapBuildingSelectedFill : NexusTheme.mapBuildingFill
                    )

                if let name = building.name, !emphasizesRouteMarkers, !buildingIDsUsingPinNames.contains(building.id) {
                    Annotation("", coordinate: building.labelCoordinate.clLocationCoordinate, anchor: .top) {
                        buildingLabel(name, spotID: labelSpotIDs[building.id])
                    }
                    .annotationTitles(.hidden)
                }
            }

            if let route = context.activeRoute {
                routeOverlay(route)
            }

            ForEach(visiblePins) { pin in
                // 地点名は Annotation の title に任せずアプリで描く。MapKit の title は地図の文字と一緒に描かれ、
                // 通信断でタイルが読めないと表示されなかった（#24 の検証）。
                Annotation("", coordinate: pin.coordinate.clLocationCoordinate, anchor: .bottom) {
                    Button { selectSpot(pin.spotID) } label: { pinLabel(for: pin) }
                        .buttonStyle(.plain)
                }
                .annotationTitles(.hidden)
            }

            if currentLocation?.phase == .tracking {
                currentLocationAnnotation
            }

            if let route = context.activeRoute {
                marker(route.origin, isOrigin: true)
                marker(route.destination, isOrigin: false)
            }
        }
        // 構内の表示に Apple の施設情報を混ぜず、Apple の建物を目立たなくする（改訂4 §6、`.flat` に決定）。
        .mapStyle(CampusMapCameraPolicy.mapStyle(elevation: elevation))
        .onMapCameraChange(frequency: .onEnd) { context in
            let previousDistance = cameraDistance
            visibleLatitudeDelta = context.region.span.latitudeDelta
            cameraDistance = context.camera.distance
            lastCamera = context.camera
            if isAdjustingFollowCamera {
                isAdjustingFollowCamera = false
                finishFollowCameraAdjustment(context, previousDistance: previousDistance)
            }
            // 利用者の操作が終わったら、同じ位置をアプリの位置として置き直す。positionedByUser が true のままだと、
            // 次の操作で値が変わらず、検索欄を閉じる・要約を畳むための通知が届かない（PR #270 のレビュー）。
            // 追従を続けて現在地へ置き直したときは、すでにアプリの位置になっている。
            if position.positionedByUser {
                position = .camera(context.camera)
            }
#if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-NexusMapCameraLog") {
                print("NexusMapCamera distance=\(context.camera.distance) latDeltaM=\(context.region.span.latitudeDelta * 111_320) rectH=\(context.rect.size.height)")
            }
#endif
        }
        // 利用者が動かした・拡大縮小した（MapKit が positionedByUser の位置に置き換える）。
        // 追従中で現在地があれば、操作が終わってから拡大・縮小か移動かを見分ける（拡大・縮小なら追従を続ける）。
        // それ以外は追従を止める（決定 3-a）。
        .onChange(of: position.positionedByUser) { _, positionedByUser in
            guard positionedByUser else { return }
            userMovedCameraSinceRouteFit = true
            backgroundInteractionHandler(.userMovedCamera)
            if currentLocation?.isFollowing == true, currentLocation?.fix != nil {
                isAdjustingFollowCamera = true
            } else {
                currentLocation?.userMovedCamera()
            }
        }
        // 追従を始めたら、利用者が先に動かした位置を同じ位置のままアプリの位置として置き直す。
        // positionedByUser が true のままだと、最初の点を待つ間の地図操作で値が変わらず、追従を止められない
        // （PR #185 のレビュー）。
        .onChange(of: currentLocation?.isFollowing) { _, isFollowing in
            isAdjustingFollowCamera = false
            followLatitudeDelta = nil
            if isFollowing == true, currentLocation?.cameraTarget == nil, position.positionedByUser, let lastCamera {
                position = .camera(lastCamera)
            }
        }
        .onChange(of: currentLocation?.cameraTarget) { _, target in
            // 利用者が操作している間は動かさない（拡大・縮小の途中で縮尺を引き戻さない）。
            if let target, !isAdjustingFollowCamera {
                moveCamera(toCurrentLocation: target.coordinate)
            }
        }
        .onChange(of: currentLocation?.returnToCampusRevision) { _, revision in
            if let revision, revision > 0 {
                moveCameraToCampus()
            }
        }
        .onAppear {
            currentLocation?.mapAppeared(contentBounds: content.bounds)
            if emphasizesRouteMarkers { fitRoute() }
        }
        .onChange(of: content.bounds) { _, bounds in currentLocation?.mapAppeared(contentBounds: bounds) }
        .onDisappear {
            isAdjustingFollowCamera = false
            currentLocation?.mapDisappeared()
        }
        // 経路案内中は、案内を始めたとき・案内中に地図へ戻ったときに現在地の取得と追従を始める（2026-12-12 決定）。
        // 経路全体へのカメラの移動（onChange、同期）のあとに走るので、追従はその後から始まる。
        .task(id: context.activeRoute?.requestID) {
            guard let routeID = context.activeRoute?.requestID else { return }
            await currentLocation?.routeGuidanceShown(routeID: routeID)
        }
        // 背面では取得しない。戻っても自動では再開しない（現在地ボタンを押し直す）。
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                currentLocation?.stop()
            }
        }
        // 選んだ地点へ移す。閉じた・地図上に無い地点（target が nil）では動かさない。
        // 選んだまま版が切り替わり、その地点の位置が変わったときも移し直す。
        .onChange(of: CampusMapFocus.target(for: context.focusedSpotID, in: content), initial: true) { _, target in
            moveCamera(to: target?.spotID)
        }
        .onChange(of: RouteCameraTrigger(routeID: context.activeRoute?.requestID, fitRevision: context.routeCameraFitRevision)) {
            fitRoute()
        }
        // コンパスと縮尺は既定の位置（右上・左上）に置くと検索欄の下に入るため、地図には出さない（#274）。
        // `MapRootView` が `mapControlsScope` で取り出し、検索欄の下・現在地ボタンの上に置く。
        // scope が無い（プレビューなど）ときだけ既定の位置に出す。
        .mapControls {
            if controlsScope == nil {
                MapCompass()
                MapScaleView()
            }
        }
        // 下端はタブバーに隠れるため、検索欄の下に出す（描画面は下端の safe area を無視して置かれる）。
        .overlay(alignment: .topLeading) {
            if let provisionalNotice, context.activeRoute == nil || context.focusedSpotID != nil {
                Text(provisionalNotice)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, NexusTheme.spacing8)
                    .padding(.vertical, NexusTheme.spacing4)
                    .background(.background.opacity(0.85), in: Capsule())
                    .padding(.top, 84)
                    .padding(.leading, NexusTheme.spacing16)
            }
        }
    }

    /// 大きな文字で案内中は始終点のラベルを優先する。地点ピンの操作と読み上げ名は保持する。
    /// 案内の画面を出している（経路を案内中で、通常の地図に戻していない）。ほかのピンを隠し建物名を薄くする（#269）。
    private var emphasizesRoute: Bool {
        context.activeRoute != nil && !context.isRouteMinimized
    }

    /// 大きな文字で案内の画面を出している間は始終点のラベルを優先する。「地図に戻る」で通常の地図に
    /// 戻したときは強調せず、建物名とピンを通常どおり出す（PR #270 のレビュー）。
    private var emphasizesRouteMarkers: Bool {
        typeSize.isAccessibilitySize && emphasizesRoute && context.focusedSpotID == nil
    }

    private struct RouteCameraTrigger: Equatable {
        let routeID: UUID?
        let fitRevision: Int
    }

    @MapContentBuilder
    private var currentLocationAnnotation: some MapContent {
#if DEBUG
        // MapKit の現在地表示にはフィクスチャの座標を渡せない。
        if CurrentLocationFixture.fromLaunchArguments(ProcessInfo.processInfo.arguments) != nil {
            if let fix = currentLocation?.fix {
                MapCircle(center: fix.coordinate.clLocationCoordinate, radius: fix.horizontalAccuracy)
                    .foregroundStyle(Color.accentColor.opacity(0.14))
                    .stroke(Color.accentColor.opacity(0.35), lineWidth: 1)
                Annotation("", coordinate: fix.coordinate.clLocationCoordinate, anchor: .center) {
                    CurrentLocationDot()
                }
                .annotationTitles(.hidden)
            }
        } else {
            UserAnnotation()
        }
#else
        UserAnnotation()
#endif
    }

    @MapContentBuilder
    private func routeOverlay(_ route: ResolvedRoute) -> some MapContent {
        ForEach(route.segments) { segment in
            if segment.coordinates.count >= 2 {
                let outdoor = segment.scope == .outdoor
                let dash: [CGFloat] = outdoor ? [] : [8, 6]
                let lineCap: CGLineCap = outdoor ? .round : .butt
                let line = MapPolyline(coordinates: segment.coordinates.map(\.clLocationCoordinate))
                line.stroke(NexusTheme.onAccent, style: StrokeStyle(lineWidth: outdoor ? 9 : 7, lineCap: lineCap, lineJoin: .round, dash: dash))
                line.stroke(Color.accentColor, style: StrokeStyle(lineWidth: outdoor ? 5 : 4, lineCap: lineCap, lineJoin: .round, dash: dash))
            }
        }
    }

    @MapContentBuilder
    private func marker(_ endpoint: RouteEndpoint, isOrigin: Bool) -> some MapContent {
        if let coordinate = endpoint.coordinate {
            Annotation("", coordinate: coordinate.clLocationCoordinate, anchor: isOrigin ? .center : .bottom) {
                CampusMapRouteMark(isOrigin: isOrigin, emphasizesLabel: emphasizesRouteMarkers)
                    .background { RouteMarkerPriorityView().allowsHitTesting(false).accessibilityHidden(true) }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(RouteAccessibilityText.marker(endpoint, isOrigin: isOrigin))
            }
            .annotationTitles(.hidden)
        }
    }

    private func fitRoute() {
        guard let route = context.activeRoute,
              let region = CampusMapRouteCamera.region(for: route, reservesSpaceAboveMarkers: context.focusedSpotID == nil)
        else { return }
        userMovedCameraSinceRouteFit = false
        currentLocation?.cameraMovedToSpot()
        setCamera(region)
    }

    private var highlightedBuildingID: String? {
        CampusMapFocus.highlightedBuildingID(for: context.focusedSpotID, in: content)
    }

    private func moveCamera(to focusedSpotID: CanonicalSpotID?) {
        guard let region = CampusMapFocus.region(
            for: focusedSpotID,
            in: content,
            visibleLatitudeDelta: visibleLatitudeDelta
        ) else {
            return
        }
        // 地点へ移したあとは、次の現在地でカメラを引き戻さない。
        currentLocation?.cameraMovedToSpot()
        setCamera(region)
    }

    /// 追従中の現在地へカメラを移す。縮尺は保つ（すでに寄っていればそのまま。追従中に利用者が選んだ縮尺は広くても保つ）。
    private func moveCamera(toCurrentLocation coordinate: CampusMapCoordinate) {
        guard let region = CurrentLocationCamera.region(
            centeredOn: coordinate,
            in: content,
            visibleLatitudeDelta: visibleLatitudeDelta,
            userLatitudeDelta: followLatitudeDelta
        ) else {
            return
        }
        setCamera(region)
    }

    /// 追従中の利用者の操作が終わった。拡大・縮小なら縮尺を受け入れて現在地へ置き直し、移動なら追従を止める。
    private func finishFollowCameraAdjustment(_ camera: MapCameraUpdateContext, previousDistance: Double?) {
        guard let currentLocation, currentLocation.isFollowing else { return }
        guard let fix = currentLocation.fix else {
            currentLocation.userMovedCamera()
            return
        }
        let visible = CampusMapFocus.Region(
            center: CampusMapCoordinate(latitude: camera.region.center.latitude, longitude: camera.region.center.longitude),
            latitudeDelta: camera.region.span.latitudeDelta,
            longitudeDelta: camera.region.span.longitudeDelta
        )
        guard CurrentLocationCamera.keepsFollowing(
            previousDistance: previousDistance,
            newDistance: camera.camera.distance,
            visibleRegion: visible,
            current: fix.coordinate
        ) else {
            currentLocation.userMovedCamera()
            return
        }
        followLatitudeDelta = camera.region.span.latitudeDelta
        moveCamera(toCurrentLocation: fix.coordinate)
    }

    /// 構内全体へカメラを戻す（「構内に戻る」ボタン）。
    private func moveCameraToCampus() {
        guard let region = Self.campusOverviewRegion(for: content) else { return }
        setCamera(region)
    }

    private func setCamera(_ region: CampusMapFocus.Region) {
        let target = Self.position(for: region)
        // 視差効果を減らす設定では、動きを見せずに切り替える。
        if reduceMotion {
            position = target
        } else {
            withAnimation(.easeInOut(duration: 0.35)) {
                position = target
            }
        }
    }

    private var visiblePins: [CampusMapContent.Pin] {
        let level = zoomLevel
        return content.pins.filter {
            CampusMapZoomPolicy.showsPin($0, at: level, focusedSpotID: context.focusedSpotID,
                                         isRouteActive: emphasizesRoute)
        }
    }

    /// ピンを出さず、建物のラベルで選ぶ地点（建物の ID → 地点）。選択中でピンが出ている建物は含めない。
    private var spotIDsSelectableByBuildingLabel: [String: CanonicalSpotID] {
        var result: [String: CanonicalSpotID] = [:]
        for pin in content.pins where CampusMapZoomPolicy.isRepresentedByBuildingLabel(pin) && pin.spotID != context.focusedSpotID {
            if let buildingID = pin.buildingID, result[buildingID] == nil {
                result[buildingID] = pin.spotID
            }
        }
        return result
    }

    /// 建物の名前。地点を表すときはタップで選べるボタンにする（44pt の当たり、#266）。
    /// 経路を表示している間は薄くして、経路の線と始終点を目立たせる。
    @ViewBuilder
    private func buildingLabel(_ name: String, spotID: CanonicalSpotID?) -> some View {
        let isDimmed = emphasizesRoute
        let text = Text(name)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.primary)
            .padding(.horizontal, NexusTheme.spacing4)
            .background(.background.opacity(0.75), in: Capsule())
            .padding(.top, NexusTheme.spacing8)
            .opacity(isDimmed ? 0.45 : 1)
        if let spotID {
            Button { selectSpot(spotID) } label: {
                text
                    .frame(minWidth: NexusTheme.minimumTapTarget, minHeight: NexusTheme.minimumTapTarget, alignment: .top)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("建物、\(name)")
            .accessibilityHint("地点の詳細を開きます")
        } else {
            text
                .allowsHitTesting(false)
                .accessibilityLabel("建物、\(name)")
        }
    }

    /// 地図の建物をタップした。形を数 m 広げて判定し、その建物の Spot を選ぶ（`CampusMapHitTest`）。
    /// どの建物にも当たらなければ、地図そのものへのタップとして Map タブへ伝える（#269）。
    private func selectBuilding(at location: CGPoint, proxy: MapProxy) {
        guard let tapped = proxy.convert(location, from: .local) else { return }
        // 指の大きさに当たる長さ（m）を、タップした位置の縮尺から測る。
        let fingerRadius = CampusMapHitTest.fingerRadiusPoints
        let metersPerPoint = proxy.convert(CGPoint(x: location.x, y: location.y + fingerRadius), from: .local)
            .map { CLLocation(latitude: $0.latitude, longitude: $0.longitude)
                .distance(from: CLLocation(latitude: tapped.latitude, longitude: tapped.longitude)) / fingerRadius }
            ?? 0
        let point = CampusMapCoordinate(latitude: tapped.latitude, longitude: tapped.longitude)
        if let spotID = CampusMapHitTest.spotID(
            at: point,
            in: content,
            toleranceMeters: CampusMapHitTest.toleranceMeters(metersPerPoint: metersPerPoint)
        ) {
            selectSpot(spotID)
        } else {
            backgroundInteractionHandler(.tapOutsideSpots)
        }
    }

    /// ピンを選んだ。Map タブが同じ canonical ID の地点詳細を開く（§5.1-3）。
    private func selectSpot(_ spotID: CanonicalSpotID) {
        selectSpotHandler(spotID)
    }

    private func pinLabel(for pin: CampusMapContent.Pin) -> some View {
        let isFocused = pin.spotID == context.focusedSpotID
        // 案内中は選択ピンの名前を上へ出し、先端付近の経路マーカーにかぶりにくくする。
        let showsNameAbove = isFocused && context.activeRoute != nil
        let nameOffset = NexusTheme.minimumTapTarget + (isFocused ? NexusTheme.spacing8 : NexusTheme.spacing4)
        return CampusMapSpotMark(appearance: pin.appearance, isFocused: isFocused)
            // タップ領域は上と左右に広げ、バッジの下端・選択ピンの先端は座標に置く。
            .frame(width: NexusTheme.minimumTapTarget, height: NexusTheme.minimumTapTarget, alignment: .bottom)
            .contentShape(Rectangle())
            .overlay(alignment: .top) {
                if !emphasizesRouteMarkers, showsPinName(pin) {
                    Text(pin.name)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, NexusTheme.spacing4)
                        .background(.background.opacity(0.75), in: Capsule())
                        .fixedSize()
                        .alignmentGuide(.top) { showsNameAbove ? $0[.bottom] : $0[.top] }
                        .offset(y: showsNameAbove ? 0 : nameOffset)
                        .allowsHitTesting(false)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                isFocused ? "選択中の地点、\(pin.name)" : "地点、\(pin.name)"
            )
    }

    // 同じ座標に同じ名前のカプセルが重なり、ピンの先端とリングを隠すのを防ぐ。
    private var pinNamesVisibleOnBuildings: Set<String> {
        let visibleIDs = Set(visiblePins.map(\.spotID))
        return Set(content.pins.compactMap { pin in
            pin.isNamedByBuildingLabel && visibleIDs.contains(pin.spotID) && showsPinName(pin) ? pin.buildingID : nil
        })
    }

    private func showsPinName(_ pin: CampusMapContent.Pin) -> Bool {
        CampusMapZoomPolicy.showsPinName(pin, at: zoomLevel, focusedSpotID: context.focusedSpotID)
    }

    private static func position(for region: CampusMapFocus.Region) -> MapCameraPosition {
        .region(MKCoordinateRegion(center: region.center.clLocationCoordinate,
                                   span: MKCoordinateSpan(latitudeDelta: region.latitudeDelta, longitudeDelta: region.longitudeDelta)))
    }

    private static func campusOverviewRegion(for content: CampusMapContent) -> CampusMapFocus.Region? {
        guard let bounds = content.bounds else { return nil }
        // 端の建物が画面の縁に掛からないよう、範囲の1割強を余白にする。
        let latitudeDelta = max(bounds.maxLatitude - bounds.minLatitude, 0.0005) * 1.25
        // 東西は余白を多めにする。地点名はピンの下に横長に出るため、東西の端のピンの名前が
        // 画面の外へはみ出さないように（#26 の確認で、西端のランドマークの名前が切れていた）。
        let longitudeDelta = max(bounds.maxLongitude - bounds.minLongitude, 0.0005) * 1.6
        // ピンは座標の上に立ち、名前は座標の下に出る。北端のピン（正門など）が検索欄に掛からないよう、
        // 中心を南北の幅の 6% だけ北へずらし、北側の余白を広げる（#266）。
        let northShift = (bounds.maxLatitude - bounds.minLatitude) * 0.06
        return CampusMapFocus.Region(
            center: CampusMapCoordinate(
                latitude: (bounds.minLatitude + bounds.maxLatitude) / 2 + northShift,
                longitude: (bounds.minLongitude + bounds.maxLongitude) / 2
            ),
            latitudeDelta: latitudeDelta,
            longitudeDelta: longitudeDelta
        )
    }

    private static func initialPosition(for content: CampusMapContent, route: ResolvedRoute?) -> MapCameraPosition {
        if let route, let region = CampusMapRouteCamera.region(for: route) { return position(for: region) }
        guard let bounds = content.bounds else { return .automatic }
#if DEBUG
        // `-NexusMapZoomLimit`：寄れる限りまで寄った状態で開く（改訂4 §6 の確認用）。カメラの範囲で止まる。
        if ProcessInfo.processInfo.arguments.contains("-NexusMapZoomLimit") {
            return .camera(MapCamera(
                centerCoordinate: CLLocationCoordinate2D(
                    latitude: (bounds.minLatitude + bounds.maxLatitude) / 2,
                    longitude: (bounds.minLongitude + bounds.maxLongitude) / 2
                ),
                distance: CampusMapCameraPolicy.expectedClosestDistance
            ))
        }
#endif
        guard let region = campusOverviewRegion(for: content) else { return .automatic }
        return position(for: region)
    }
}

/// SwiftUI の Annotation には重なり順を指定する API がないため、MapKit の注釈ビューが祖先にあるとき優先度を付ける。
private struct RouteMarkerPriorityView: UIViewRepresentable {
    func makeUIView(context: Context) -> PriorityView { PriorityView() }

    func updateUIView(_ view: PriorityView, context: Context) {
        view.prioritizeAnnotation()
    }

    static func dismantleUIView(_ view: PriorityView, coordinator: ()) {
        view.restorePriority()
    }

    final class PriorityView: UIView {
        private weak var annotation: MKAnnotationView?
        private var previousPriority: MKAnnotationViewZPriority?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window == nil {
                restorePriority()
            } else {
                prioritizeAnnotation()
            }
        }

        func prioritizeAnnotation() {
            guard window != nil else { return }
            var ancestor = superview
            while let view = ancestor {
                if let annotationView = view as? MKAnnotationView {
                    if annotation !== annotationView {
                        restorePriority()
                        annotation = annotationView
                        previousPriority = annotationView.zPriority
                    }
                    annotationView.zPriority = .max
                    return
                }
                ancestor = view.superview
            }
        }

        func restorePriority() {
            // MapKit が注釈ビューを再利用しても、ほかのピンに優先度を引き継がない。
            if let annotation, let previousPriority, annotation.zPriority == .max {
                annotation.zPriority = previousPriority
            }
            annotation = nil
            previousPriority = nil
        }
    }
}

extension CampusMapContent.Building {
    /// 穴を内側の多角形として持つ MapKit の多角形。
    var mkPolygon: MKPolygon {
        let interiors = holes.map { ring in
            MKPolygon(coordinates: ring.map(\.clLocationCoordinate), count: ring.count)
        }
        return MKPolygon(
            coordinates: outline.map(\.clLocationCoordinate),
            count: outline.count,
            interiorPolygons: interiors
        )
    }
}

extension MapSurfaceProvider {
    /// MapKit の描画面。`provisionalNotice` は正式な地図データでないときの注記。
    static func mapKit(content: CampusMapContent, provisionalNotice: String? = nil) -> MapSurfaceProvider {
        MapSurfaceProvider(identifier: "mapkit") { context in
            AnyView(MapKitMapSurfaceView(
                content: content,
                context: context,
                provisionalNotice: provisionalNotice
            ))
        }
    }
}

#if DEBUG
extension MapKitMapSurfaceView {
    static let coversTilesForOfflineCheck = ProcessInfo.processInfo.arguments.contains("-NexusMapOfflineLike")

    /// `.flat` と `.realistic` を見比べるための DEBUG 専用の入口（改訂4 §6・§7.2 の2）。本番は常に `.flat`。
    static func debugComparing(
        content: CampusMapContent,
        context: MapSurfaceContext,
        provisionalNotice: String?,
        elevation: MapStyle.Elevation
    ) -> MapKitMapSurfaceView {
        MapKitMapSurfaceView(content: content, context: context, provisionalNotice: provisionalNotice, elevation: elevation)
    }
}

extension MapSurfaceProvider {
    /// DEBUG 専用。`elevation` を変えて描く（`-NexusMapElevation realistic`）。
    static func mapKitComparing(content: CampusMapContent, provisionalNotice: String?, elevation: MapStyle.Elevation) -> MapSurfaceProvider {
        MapSurfaceProvider(identifier: "mapkit") { context in
            AnyView(MapKitMapSurfaceView.debugComparing(
                content: content,
                context: context,
                provisionalNotice: provisionalNotice,
                elevation: elevation
            ))
        }
    }
}

/// `.flat`（本番）と `.realistic`（比較用）を切り替えて見る。
private struct ElevationComparisonPreview: View {
    @State private var isRealistic = false
    @State private var focusedSpotID: CanonicalSpotID?

    var body: some View {
        MapKitMapSurfaceView.debugComparing(
            content: .offlineCheck,
            context: MapSurfaceContext(focusedSpotID: focusedSpotID, selectedFloorID: nil),
            provisionalNotice: CampusMapContent.offlineCheckNotice,
            elevation: isRealistic ? .realistic : .flat
        )
        .id(isRealistic)
        .environment(\.mapSpotSelectionHandler) { focusedSpotID = $0 }
        .overlay(alignment: .bottom) {
            Toggle("3D（.realistic）で比較", isOn: $isRealistic)
                .padding(NexusTheme.spacing16)
                .nexusCard()
                .padding(NexusTheme.spacing16)
        }
    }
}

#Preview("検証用の14棟") {
    MapKitMapSurfaceView(
        content: .offlineCheck,
        context: .empty,
        provisionalNotice: CampusMapContent.offlineCheckNotice
    )
}

#Preview("検証用の14棟・.flat と .realistic の比較") {
    ElevationComparisonPreview()
}
#endif
