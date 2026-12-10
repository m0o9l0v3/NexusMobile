import Foundation

/// Map 上で選択されている地点。
///
/// タブ切替で失われてはならない状態なので、`NavigationPath` ではなく `MapStore` が持つ。
/// Figma `2639:1550` でも地点詳細は地図上のカードとして描かれている。
struct MapSelection: Equatable, Sendable {
    let canonicalSpotID: CanonicalSpotID
    /// 展示・イベントから来た場合の展示ID。同じ地点の別展示を区別するために捨てない。
    let eventID: String?
    /// どのタブから選択されたか。
    let origin: AppTab
}

enum SpotDetailFetchResult: Equatable, Sendable {
    case fresh(SpotDetailPresentation)
    case saved(SpotDetailPresentation, NexusSavedMetadata)
    /// 公開データに存在しない canonical ID。受付など別地点へ置換しない。
    case unknownSpot(CanonicalSpotID)
}

enum MapSpotDetailState: Equatable, Sendable {
    case none
    case loading(CanonicalSpotID)
    case loaded(SpotDetailPresentation)
    case saved(SpotDetailPresentation, NexusSavedMetadata)
    case unknown(CanonicalSpotID)
    case failed(CanonicalSpotID, NexusStateMessage)
}

/// 地図描画面へ渡す選択状態・版・案内中の経路。
struct MapSurfaceContext: Equatable, Sendable {
    let focusedSpotID: CanonicalSpotID?
    let selectedFloorID: String?
    /// 表示中の bundle の版の通し番号（`MapStore.contentRevision`、M1-7）。
    /// 描画面はこの値が変わったときだけ描く内容を読み直す。
    let contentRevision: Int

    let activeRoute: ResolvedRoute?
    let routeCameraFitRevision: Int
    /// 案内を続けたまま通常の地図に戻している（#269）。経路の線は残し、ピンと建物名は通常どおり出す。
    let isRouteMinimized: Bool

    init(focusedSpotID: CanonicalSpotID?, selectedFloorID: String?, contentRevision: Int = 0,
         activeRoute: ResolvedRoute? = nil, routeCameraFitRevision: Int = 0, isRouteMinimized: Bool = false) {
        self.activeRoute = activeRoute
        self.isRouteMinimized = isRouteMinimized
        self.routeCameraFitRevision = routeCameraFitRevision
        self.focusedSpotID = focusedSpotID
        self.selectedFloorID = selectedFloorID
        self.contentRevision = contentRevision
    }

    static let empty = MapSurfaceContext(focusedSpotID: nil, selectedFloorID: nil)
}
