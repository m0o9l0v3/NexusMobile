import Foundation

/// 現在地の取得・青い点・追従（#29）。
///
/// - 取得は Map の現在地ボタン（`currentLocationButtonTapped()`）から始める。Map を開いただけでは
///   取得も追従もせず、アプリの説明も出さない（#25 の決定 A、オーナー決定 3-a）。
/// - 例外として、経路案内中に Map が出たときは自動で取得と追従を始める（`routeGuidanceShown(routeID:)`、
///   2026-12-12 オーナー決定）。権限の確認は現在地ボタンと同じ入口を通す。
/// - 権限は `LocationPermissionStore`（#25）に任せる。`allowed` になったら `onReady` で取得を始め、
///   失敗は `reportAcquisitionFailure()`、成功は `reportAcquisitionSuccess()` で返す。
///   「もう一度試す」は `onRetryAcquisition` で受ける。
/// - 追従は利用者が地図を動かすと止める（Apple のマップと同じ）。拡大・縮小だけなら追従を続け、利用者の縮尺を保つ
///   （見分けるのは地図の描画面。`CurrentLocationCamera.keepsFollowing`）。
/// - 構外でも現在地へカメラを移して追従し、「構内から離れています」バナーの「構内に戻る」で構内全体へ戻せる。
///   地図の内容が無ければ構内かどうかを判断しない。
/// - 架空の現在地は置かない。使える点が届くまで青い点は出さない。
@MainActor
@Observable
final class CurrentLocationStore {
    enum Phase: Equatable, Sendable {
        /// 取得していない。
        case idle
        /// 取得を始め、最初の使える点を待っている。
        case locating
        /// 現在地がある。青い点を出す。
        case tracking
        /// 待ち時間内に使える点が届かなかった、または位置の配信が終わった。
        /// 理由の表示（「もう一度試す」）は LocationPermissionStore が出す。
        case failed
    }

    /// 追従中にカメラを移す先。`revision` は、同じ位置のままボタンを押し直したときにも移し直すための通し番号。
    struct CameraTarget: Equatable, Sendable {
        let coordinate: CampusMapCoordinate
        let revision: Int
    }

    let permission: LocationPermissionStore
    let settings: LocationAcquisitionSettings

    private(set) var phase: Phase = .idle
    private(set) var fix: LocationFix?
    private(set) var isFollowing = false
    /// 余白を足した構内の範囲。地図の内容が無ければ nil。
    private(set) var campusArea: CampusMapBounds?
    /// 地図（MapKit の描画面）が出ているか。出ていなければ現在地ボタンを出さない。
    private(set) var isMapShown = false
    private(set) var cameraTarget: CameraTarget?
    /// 構内全体へカメラを戻す要求の通し番号。`returnToCampus()` で増え、地図描画面が構内全体へ移す。
    private(set) var returnToCampusRevision = 0
    /// 「構内に戻る」を押したあとに構外の案内を隠しているか。
    private(set) var isOffCampusNoticeDismissed = false

    @ObservationIgnored private let updates: LocationUpdatesProviding
    @ObservationIgnored private let timeoutScheduler: LocationTimeoutScheduling
    @ObservationIgnored private var cancelTimeout: (@MainActor () -> Void)?
    @ObservationIgnored private var cameraRevision = 0
    /// 現在地ボタンからの権限の確認を待っているか。Map を離れた・背面に回った・止めたときに取り消し、
    /// そのあとで権限の確認（説明シート・OS のダイアログ）が終わっても取得を始めない（PR #185 のレビュー）。
    @ObservationIgnored private var isAwaitingPermission = false
    /// 最後に自動で取得を始めた経路案内。同じ案内で Map を出し直したときに、アプリの説明を繰り返さないために持つ。
    @ObservationIgnored private var lastGuidedRouteID: UUID?
    /// 「もう一度試す」から始めた権限の確認。試験で終わりを待つために持つ。
    @ObservationIgnored private(set) var pendingRetry: Task<Void, Never>?

    init(
        permission: LocationPermissionStore,
        updates: LocationUpdatesProviding,
        settings: LocationAcquisitionSettings = .provisional,
        timeoutScheduler: LocationTimeoutScheduling? = nil
    ) {
        self.permission = permission
        self.updates = updates
        self.settings = settings
        self.timeoutScheduler = timeoutScheduler ?? TaskLocationTimeoutScheduler()
        // 経路の作業（出発地の「現在地」）で onReady を使うときは、`.useAsStartPoint` をここと分けて渡す。
        permission.onReady = { [weak self] action in
            guard action == .showCurrentLocation, let self, self.isAwaitingPermission else { return }
            self.isAwaitingPermission = false
            guard self.isMapShown else { return }
            self.beginFollowing()
        }
        permission.onRetryAcquisition = { [weak self] in
            // 「もう一度試す」は Map の上の表示から押す。Map が出ていなければ始めない。
            // 失敗の間に精度・権限が変わっていることがあるので、現在地ボタンと同じ権限の確認を通す
            // （必要なら一時的な正確な位置を尋ねる。PR #185 のレビュー）。
            guard let self, self.isMapShown else { return }
            self.pendingRetry = Task { @MainActor [weak self] in
                await self?.requestLocationForButton()
            }
        }
    }

    var campusPresence: CampusPresence {
        CampusPresence.evaluate(fix, in: campusArea)
    }

    /// 位置情報オフ（#31）：拒否・機能制限・位置情報サービスのオフ。設定を変えるまで現在地を使えない。
    /// 現在地ボタンに斜線の記号を出す。理由の表示は押したときだけ出す（Map を開いただけでは出さない、#25 の決定 A）。
    /// 精度不足は押すと一時的な正確な位置を尋ねられるので含めない。まだ尋ねていない・「後で」も含めない。
    var isLocationOff: Bool {
        if case .denied = permission.state { return true }
        return false
    }

    /// 「構内から離れています」を出すか。
    var showsOffCampusNotice: Bool {
        phase == .tracking && campusPresence == .offCampus && !isOffCampusNoticeDismissed
    }

    /// 許可済みの正確な位置だけを短時間取り直す。権限の説明や追従は始めない。
    func routePreviewFix() async -> LocationFix? {
        await permission.refresh()
        guard permission.canAcquirePreciseLocation, !Task.isCancelled else { return nil }
        if let fix, fix.isUsableForRoute(settings: settings) { return fix }
        guard let result = await updates.previewFix(settings: settings), !Task.isCancelled else { return nil }
        await permission.refresh()
        return permission.canAcquirePreciseLocation && !Task.isCancelled ? result : nil
    }

    // MARK: - 操作

    /// 現在地ボタン。権限の確認（必要ならアプリの説明・一時的な正確な位置の確認）から始める。
    func currentLocationButtonTapped() async {
        // 取得に失敗したあと（待ち時間切れ・配信の終了）のボタンは「もう一度試す」と同じに扱う。
        // 失敗の記録が残ったままだと、権限の確認は「取得できません」の表示を返すだけで始め直さない。
        // Map を離れる・背面に回ると phase は idle に戻るが、権限側の失敗の記録（unavailable）は残るので、
        // 両方を見る（PR #185 のレビュー）。
        if phase == .failed || permission.state == .unavailable, isMapShown {
            permission.retryAcquisition()
            await pendingRetry?.value
            return
        }
        await requestLocationForButton()
    }

    /// 経路案内中に Map が出た（案内を始めた・案内中に Map タブへ戻った）。取得と追従を自動で始める
    /// （2026-12-12 オーナー決定。3-a の例外）。
    ///
    /// - 新しい案内では、現在地ボタンと同じ権限の確認を通す（必要ならアプリの説明・一時的な正確な位置の確認）。
    /// - 同じ案内で出し直したときは、正確な位置をすでに使えるときだけ始める（「後で」を選んだ人に説明を繰り返さない）。
    /// - 位置情報オフ（拒否・機能制限・サービスのオフ）では何もしない。理由の表示は現在地ボタンから出す。
    /// - すでに追従中なら何もしない（利用者が選んだ縮尺を保つ）。
    func routeGuidanceShown(routeID: UUID) async {
        let isNewGuidance = routeID != lastGuidedRouteID
        lastGuidedRouteID = routeID
        guard isMapShown, !isFollowing else { return }
        await permission.refresh()
        guard isMapShown, !isFollowing, !isLocationOff, !Task.isCancelled else { return }
        if !isNewGuidance, !permission.canAcquirePreciseLocation { return }
        await currentLocationButtonTapped()
    }

    /// 現在地ボタンと「もう一度試す」に共通の、権限の確認から取得までの入口。
    private func requestLocationForButton() async {
        // 権限・一時的な正確な位置のダイアログを出している間の2度目の操作は受けない。受けると、先の確認の答えを
        // 待つ印をこちらが消してしまい、許可されても取得が始まらない。
        guard !permission.isRequestingAuthorization else { return }
        isAwaitingPermission = true
        await permission.requestLocation(for: .showCurrentLocation)
        // 説明シートを出したときは答えを待つ。それ以外（使えない・すでに始めた）は待たない。
        if !permission.isExplanationPresented {
            isAwaitingPermission = false
        }
    }

    /// 利用者が地図を動かした・拡大縮小した。追従を止める（青い点と取得は続ける）。
    func userMovedCamera() {
        guard isFollowing else { return }
        isFollowing = false
        cameraTarget = nil
    }

    /// 地点を選んでカメラがそこへ移った。追従を止め、次の点でカメラを引き戻さない。
    func cameraMovedToSpot() {
        userMovedCamera()
    }

    /// 構外の案内から「構内に戻る」を押した。追従を止め（青い点と取得は続ける）、構内全体へカメラを戻して案内を閉じる。
    func returnToCampus() {
        userMovedCamera()
        isOffCampusNoticeDismissed = true
        returnToCampusRevision += 1
    }

    // MARK: - 地図からの知らせ

    /// 地図が出た・内容が変わった。`bounds` は地図の内容の範囲（建物・ピン）。
    func mapAppeared(contentBounds bounds: CampusMapBounds?) {
        isMapShown = true
        campusArea = bounds?.expanded(byMeters: settings.campusMarginMeters)
        refreshCameraTarget()
    }

    /// 地図を離れた（タブの切替・背面）。取得を止める。戻っても自動では再開しない（決定 A・3-a）。
    func mapDisappeared() {
        isMapShown = false
        stop()
    }

    /// 権限の状態が変わった（設定アプリでの変更、一時的な正確な位置の期限切れなど）。
    /// 使えなくなったら取得を止め、青い点を消す。おおよその位置は出さない。
    func permissionStateChanged(_ state: LocationPermissionState) {
        switch state {
        case .allowed, .unavailable:
            return
        case .notAsked, .deferred, .reducedAccuracy, .denied:
            // 確認の途中（初回の許可で精度がおおよそになり、一時的な正確な位置を尋ねている間など）の
            // 待ちは取り消さない。取得と青い点だけを止める。
            stopAcquisition()
        }
    }

    /// 取得を止め、青い点を消す。待っている権限の確認の結果でも、取得を始め直さない。
    func stop() {
        isAwaitingPermission = false
        stopAcquisition()
    }

    private func stopAcquisition() {
        updates.stop()
        cancelTimeout?()
        cancelTimeout = nil
        phase = .idle
        fix = nil
        isFollowing = false
        cameraTarget = nil
        isOffCampusNoticeDismissed = false
    }

    // MARK: - 取得

    private func beginFollowing() {
        isFollowing = true
        isOffCampusNoticeDismissed = false
        switch phase {
        case .tracking:
            cameraRevision += 1
            refreshCameraTarget()
        case .locating:
            break
        case .idle, .failed:
            startUpdates()
        }
    }

    private func startUpdates() {
        phase = .locating
        fix = nil
        cameraTarget = nil
        isOffCampusNoticeDismissed = false
        updates.start(settings: settings) { [weak self] event in
            self?.handle(event)
        }
        cancelTimeout?()
        cancelTimeout = timeoutScheduler.schedule(after: settings.acquisitionTimeout) { [weak self] in
            self?.acquisitionTimedOut()
        }
    }

    /// 取得処理からの知らせ。試験からも直接呼ぶ。
    func handle(_ event: LocationUpdateEvent) {
        guard phase == .locating || phase == .tracking else { return }
        switch event {
        case .fix(let newFix):
            guard newFix.horizontalAccuracy >= 0,
                  newFix.horizontalAccuracy <= settings.maximumHorizontalAccuracy
            else { return }
            if phase == .tracking, let fix,
               newFix.timestamp.timeIntervalSince(fix.timestamp) < settings.minimumUpdateInterval.timeInterval {
                return
            }
            fix = newFix
            if campusPresence != .offCampus {
                isOffCampusNoticeDismissed = false
            }
            if phase == .locating {
                phase = .tracking
                cancelTimeout?()
                cancelTimeout = nil
                permission.reportAcquisitionSuccess()
            }
            refreshCameraTarget()
        case .unavailable:
            // 待ち時間（取得中）で判断する。追従中なら最後の点を残す。
            break
        case .ended:
            // 配信が終わった。古い点を残さず、「もう一度試す」で始め直せる状態にする（PR #185 のレビュー）。
            acquisitionFailed()
        }
    }

    private func acquisitionTimedOut() {
        guard phase == .locating else { return }
        acquisitionFailed()
    }

    private func acquisitionFailed() {
        updates.stop()
        cancelTimeout?()
        cancelTimeout = nil
        phase = .failed
        fix = nil
        isFollowing = false
        cameraTarget = nil
        isOffCampusNoticeDismissed = false
        permission.reportAcquisitionFailure()
    }

    /// 追従中なら構内・構外を問わずカメラを現在地へ移す。
    private func refreshCameraTarget() {
        guard isFollowing, let fix else {
            cameraTarget = nil
            return
        }
        cameraTarget = CameraTarget(coordinate: fix.coordinate, revision: cameraRevision)
    }
}

private extension Duration {
    var timeInterval: TimeInterval {
        let (seconds, attoseconds) = components
        return TimeInterval(seconds) + TimeInterval(attoseconds) / 1e18
    }
}
