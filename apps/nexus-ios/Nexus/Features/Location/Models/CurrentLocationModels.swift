import Foundation

/// 取得した現在地の1点（#29）。
///
/// アプリの中だけで使う。サーバーへは送らない（Info.plist と説明シートの約束「現在地は Nexus のサーバーへ送りません」）。
struct LocationFix: Equatable, Sendable {
    let coordinate: CampusMapCoordinate
    /// 水平方向の誤差（メートル、半径）。
    let horizontalAccuracy: Double
    let timestamp: Date

    func isUsableForRoute(settings: LocationAcquisitionSettings, now: Date = .now) -> Bool {
        let age = now.timeIntervalSince(timestamp)
        return age >= 0 && age <= 15 && horizontalAccuracy >= 0
            && horizontalAccuracy <= settings.maximumHorizontalAccuracy
    }
}

/// 取得処理から届く知らせ。
enum LocationUpdateEvent: Equatable, Sendable {
    case fix(LocationFix)
    /// OS が一時的に位置を出せないと知らせた（屋内など）。すぐには失敗にせず、取得の待ち時間で判断する。
    case unavailable
    /// 位置の配信そのものが終わった（ストリームの終了・例外）。待っても次の点は来ないので、取得失敗として扱う。
    case ended
}

/// 現在地の取得と構内判定の設定（#29）。
///
/// **すべて仮の値**。最終値は #80 の実機確認（GPS の精度・電池）で決める。値はここ1か所にまとめ、
/// 他の場所に数値を書かない。
struct LocationAcquisitionSettings: Equatable, Sendable {
    /// OS に伝える使い方（`CLLocationUpdate.LiveConfiguration`）。構内を歩いて回る使い方に合わせる。
    enum Activity: Equatable, Sendable {
        case `default`
        /// 車以外の移動の案内（徒歩の案内）。
        case otherNavigation
        case fitness
    }

    var activity: Activity
    /// 最初の1点を待つ時間。過ぎても使える点が無ければ「現在地を取得できません」にする。
    var acquisitionTimeout: Duration
    /// この誤差（メートル）より大きい点は使わない（青い点にも、取得できたことにもしない）。
    var maximumHorizontalAccuracy: Double
    /// 青い点を動かす最短の間隔。これより短い間隔で届いた点は捨てる（描き直しを減らす）。
    var minimumUpdateInterval: Duration
    /// 構内とみなす範囲を、地図の内容の範囲（建物・ピン）から外へ広げる幅（メートル）。
    /// 構内の端（門・駐車場）に立っている人や、屋外の GPS の誤差（数十メートル）で「構内から離れています」が
    /// 出ないよう、100 m にする。
    var campusMarginMeters: Double

    static let provisional = LocationAcquisitionSettings(
        activity: .otherNavigation,
        acquisitionTimeout: .seconds(15),
        maximumHorizontalAccuracy: 50,
        minimumUpdateInterval: .seconds(1),
        campusMarginMeters: 100
    )

    /// Info.plist の `NSLocationTemporaryUsageDescriptionDictionary` のキー（オーナー決定 1-a）。
    static let temporaryFullAccuracyPurposeKey = "CurrentLocation"
}

/// 現在地が構内にあるか（オーナー決定 2-a）。
enum CampusPresence: Equatable, Sendable {
    case onCampus
    case offCampus
    /// 地図の内容が無い、または現在地がまだ無い。構内かどうかを判断しない。
    case unknown

    /// - Parameter campusArea: 余白を足した構内の範囲（`CampusMapBounds.expanded(byMeters:)`）。nil なら判断しない。
    static func evaluate(_ fix: LocationFix?, in campusArea: CampusMapBounds?) -> CampusPresence {
        guard let fix, let campusArea else { return .unknown }
        return campusArea.contains(fix.coordinate) ? .onCampus : .offCampus
    }
}

/// 追従中のカメラの移動先（#29）。
enum CurrentLocationCamera {
    /// 移動後の南北の幅を、拡大表示に切り替わる幅のこの割合にする（`CampusMapFocus.zoomRatio` と同じ考え方）。
    static let zoomRatio = 0.8

    /// 追従中の操作を拡大・縮小とみなす、カメラの距離の変化の割合（5%）。移動・回転では距離はほぼ変わらない。
    static let zoomChangeThreshold = 0.05

    /// 現在地を中心にした表示範囲。すでにもっと寄っていればその縮尺を保つ（利用者が寄せた縮尺を勝手に戻さない）。
    /// 追従中に利用者が拡大・縮小した縮尺（`userLatitudeDelta`）があれば、広くても狭くてもそのまま使う。
    /// 地図の内容が無ければ nil。
    static func region(
        centeredOn coordinate: CampusMapCoordinate,
        in content: CampusMapContent,
        visibleLatitudeDelta: Double?,
        userLatitudeDelta: Double? = nil
    ) -> CampusMapFocus.Region? {
        guard let policy = CampusMapZoomPolicy(content: content) else { return nil }
        let target = policy.contentLatitudeSpan * CampusMapZoomPolicy.detailRatio * zoomRatio
        let latitudeDelta = userLatitudeDelta ?? min(visibleLatitudeDelta ?? target, target)
        return CampusMapFocus.Region(
            center: coordinate,
            latitudeDelta: latitudeDelta,
            // `CampusMapFocus.region` と同じく、縦長の画面で南北の幅を縮尺の基準にする。
            longitudeDelta: latitudeDelta * 0.25
        )
    }

    /// 追従中に利用者が地図を操作し終えたとき、追従を続けるか。
    ///
    /// 拡大・縮小（カメラの距離が変わった）で、現在地がまだ画面の中にあれば続ける（利用者の縮尺を優先し、
    /// 現在地を中心に置き直す）。距離が変わらない操作（移動・回転）や、現在地が画面の外へ出た拡大は、
    /// 別の場所を見たいとみなして止める。
    static func keepsFollowing(
        previousDistance: Double?,
        newDistance: Double,
        visibleRegion: CampusMapFocus.Region,
        current: CampusMapCoordinate
    ) -> Bool {
        guard let previousDistance, previousDistance > 0, newDistance > 0 else { return false }
        guard abs(newDistance / previousDistance - 1) >= zoomChangeThreshold else { return false }
        return abs(current.latitude - visibleRegion.center.latitude) <= visibleRegion.latitudeDelta / 2
            && abs(current.longitude - visibleRegion.center.longitude) <= visibleRegion.longitudeDelta / 2
    }
}

/// 現在地まわりの VoiceOver の文言。View とテストが同じものを見る。
enum CurrentLocationAccessibilityText {
    static let buttonLabel = "現在地"
    static let buttonHint = "地図を現在地に合わせ、移動に合わせて動かします。"
    static let dotLabel = "現在地"
    static let offCampusTitle = "構内から離れています"
    static let offCampusDetail = "現在地を表示中"
    static let returnToCampusButtonTitle = "構内に戻る"

    /// 位置情報オフ（#31）のときの値とヒント。押すと理由の表示（下のシート）を出す。
    static let locationOffValue = "位置情報オフ"
    static let locationOffHint = "位置情報が使えない理由と、次の操作を表示します。"

    static func buttonValue(phase: CurrentLocationStore.Phase, isFollowing: Bool, isLocationOff: Bool = false) -> String {
        if isLocationOff, phase == .idle {
            return locationOffValue
        }
        switch phase {
        case .locating:
            return "取得中"
        case .tracking:
            return isFollowing ? "追従中" : "追従していません"
        case .failed:
            return "取得できませんでした"
        case .idle:
            return ""
        }
    }
}
