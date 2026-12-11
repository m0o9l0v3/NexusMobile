import XCTest
@testable import Nexus

/// 現在地の取得・青い点・追従（#29）の状態遷移。位置・失敗・精度はスタブで差し込み、待ち時間は手で切らす。
@MainActor
final class CurrentLocationStoreTests: XCTestCase {
    private let campus = CampusMapBounds(CampusMapCoordinate(latitude: 42.7700, longitude: 141.6790))
        .including(CampusMapCoordinate(latitude: 42.7730, longitude: 141.6840))
    private let onCampus = CampusMapCoordinate(latitude: 42.7710, longitude: 141.6810)
    /// 構内の南端から約 500 m。
    private let offCampus = CampusMapCoordinate(latitude: 42.7655, longitude: 141.6815)

    private func makeStore(
        _ snapshot: LocationPermissionSnapshot = .init(authorization: .authorizedWhenInUse),
        answer: LocationPermissionSnapshot? = nil,
        temporaryFullAccuracyAnswer: LocationAccuracy = .reduced,
        mapShown: Bool = true
    ) -> (CurrentLocationStore, StubLocationPermissionProvider, StubLocationUpdatesProvider, ManualTimeoutScheduler) {
        let permissionProvider = StubLocationPermissionProvider(
            snapshot,
            answer: answer,
            temporaryFullAccuracyAnswer: temporaryFullAccuracyAnswer
        )
        let updates = StubLocationUpdatesProvider()
        let timer = ManualTimeoutScheduler()
        let store = CurrentLocationStore(
            permission: LocationPermissionStore(provider: permissionProvider),
            updates: updates,
            timeoutScheduler: timer
        )
        if mapShown {
            store.mapAppeared(contentBounds: nil)
        }
        return (store, permissionProvider, updates, timer)
    }

    private func fix(_ coordinate: CampusMapCoordinate, accuracy: Double = 10, at seconds: TimeInterval = 0) -> LocationUpdateEvent {
        .fix(LocationFix(coordinate: coordinate, horizontalAccuracy: accuracy, timestamp: Date(timeIntervalSince1970: seconds)))
    }

    // MARK: - Map を開いただけでは何もしない（決定 A・3-a）

    func testOpeningMapDoesNotStartAcquisitionOrExplain() {
        let (store, permissionProvider, updates, _) = makeStore(.init(authorization: .notDetermined), mapShown: false)

        store.mapAppeared(contentBounds: campus)

        XCTAssertTrue(store.isMapShown)
        XCTAssertEqual(store.phase, .idle)
        XCTAssertFalse(store.isFollowing)
        XCTAssertEqual(updates.startCount, 0)
        XCTAssertFalse(store.permission.isExplanationPresented)
        XCTAssertEqual(permissionProvider.requestCount, 0)
        XCTAssertNil(store.fix)
    }

    // MARK: - 現在地ボタン → 権限 → 取得

    func testButtonWhenAllowedStartsAcquisitionAndFollowing() async {
        let (store, _, updates, timer) = makeStore()
        store.mapAppeared(contentBounds: campus)

        await store.currentLocationButtonTapped()

        XCTAssertEqual(updates.startCount, 1)
        XCTAssertEqual(store.phase, .locating)
        XCTAssertTrue(store.isFollowing)
        XCTAssertNil(store.fix, "使える点が届くまで青い点を出さない（架空の現在地なし）")
        XCTAssertEqual(timer.scheduledDelays, [LocationAcquisitionSettings.provisional.acquisitionTimeout])
    }

    func testButtonWhenNotAskedShowsExplanationAndDoesNotStart() async {
        let (store, _, updates, _) = makeStore(.init(authorization: .notDetermined))

        await store.currentLocationButtonTapped()

        XCTAssertTrue(store.permission.isExplanationPresented)
        XCTAssertEqual(updates.startCount, 0)
        XCTAssertEqual(store.phase, .idle)
    }

    func testAllowingInExplanationStartsAcquisition() async {
        let (store, _, updates, _) = makeStore(
            .init(authorization: .notDetermined),
            answer: .init(authorization: .authorizedWhenInUse)
        )
        await store.currentLocationButtonTapped()

        await store.permission.confirmExplanation()

        XCTAssertEqual(updates.startCount, 1)
        XCTAssertEqual(store.phase, .locating)
        XCTAssertTrue(store.isFollowing)
    }

    func testDeniedDoesNotStartAndShowsGuidance() async {
        let (store, _, updates, _) = makeStore(.init(authorization: .denied))

        await store.currentLocationButtonTapped()

        XCTAssertEqual(updates.startCount, 0)
        XCTAssertEqual(store.permission.guidance?.actions, [.openSettings, .chooseStartManually])
    }

    func testAllowingFromRoutePreviewDoesNotStartMapAcquisition() async {
        let (store, _, updates, _) = makeStore(
            .init(authorization: .notDetermined),
            answer: .init(authorization: .authorizedWhenInUse)
        )
        await store.permission.refresh()

        await store.permission.confirmInlineExplanation(for: .useAsStartPoint)

        XCTAssertEqual(updates.startCount, 0, "出発地のための許可では、地図の取得・追従を始めない")
        XCTAssertFalse(store.isFollowing)
    }

    // MARK: - 停止後に終わった権限の確認（PR #185 のレビュー）

    func testLeavingMapBeforeExplanationAnswerDoesNotStartLater() async {
        let (store, _, updates, _) = makeStore(
            .init(authorization: .notDetermined),
            answer: .init(authorization: .authorizedWhenInUse)
        )
        await store.currentLocationButtonTapped()

        store.mapDisappeared()
        await store.permission.confirmExplanation()

        XCTAssertEqual(updates.startCount, 0, "別のタブで取得を始めない")
        XCTAssertEqual(store.phase, .idle)
        XCTAssertFalse(store.isFollowing)
    }

    func testBackgroundStopBeforeExplanationAnswerDoesNotStartOnReturn() async {
        let (store, _, updates, _) = makeStore(
            .init(authorization: .notDetermined),
            answer: .init(authorization: .authorizedWhenInUse)
        )
        await store.currentLocationButtonTapped()

        store.stop()
        await store.permission.confirmExplanation()

        XCTAssertEqual(updates.startCount, 0, "復帰時にボタンを押し直さず追従を始めない")
    }

    func testReadyWithoutButtonDoesNotStart() async {
        let (store, _, updates, _) = makeStore()

        // 経路の作業など、現在地ボタン以外から .showCurrentLocation が届いた場合。
        await store.permission.requestLocation(for: .showCurrentLocation)

        XCTAssertEqual(updates.startCount, 0)
    }

    func testRetryAfterLeavingMapDoesNotStart() async {
        let (store, _, updates, timer) = makeStore()
        await store.currentLocationButtonTapped()
        timer.fire()

        store.mapDisappeared()
        store.permission.retryAcquisition()
        await store.pendingRetry?.value

        XCTAssertEqual(updates.startCount, 1)
        XCTAssertNil(store.pendingRetry)
        XCTAssertEqual(store.phase, .idle)
    }

    /// 取得失敗のあとで「正確な位置情報」がオフになった（一時的な許可の期限切れなど）。
    func testRetryAfterAccuracyReducedAsksTemporaryFullAccuracy() async {
        let (store, permissionProvider, updates, timer) = makeStore(temporaryFullAccuracyAnswer: .full)
        await store.currentLocationButtonTapped()
        timer.fire()
        permissionProvider.simulateChange(.init(authorization: .authorizedWhenInUse, accuracy: .reduced))
        XCTAssertEqual(store.permission.state, .unavailable, "取得失敗が精度より優先される")

        store.permission.retryAcquisition()
        await store.pendingRetry?.value

        XCTAssertEqual(permissionProvider.temporaryFullAccuracyRequestCount, 1)
        XCTAssertEqual(updates.startCount, 2)
        XCTAssertEqual(store.phase, .locating)
    }

    func testRetryAfterAccuracyReducedAndDeclinedShowsGuidanceWithoutStarting() async {
        let (store, permissionProvider, updates, timer) = makeStore(temporaryFullAccuracyAnswer: .reduced)
        await store.currentLocationButtonTapped()
        timer.fire()
        permissionProvider.simulateChange(.init(authorization: .authorizedWhenInUse, accuracy: .reduced))

        store.permission.retryAcquisition()
        await store.pendingRetry?.value

        XCTAssertEqual(permissionProvider.temporaryFullAccuracyRequestCount, 1)
        XCTAssertEqual(updates.startCount, 1, "おおよその位置で取得を始めない")
        XCTAssertEqual(store.permission.state, .reducedAccuracy)
        XCTAssertEqual(store.permission.guidance?.actions, [.openSettings, .chooseStartManually], "案内を消さない")
    }

    func testFirstGrantWithReducedAccuracyAsksTemporaryAndStarts() async {
        let (store, permissionProvider, updates, _) = makeStore(
            .init(authorization: .notDetermined),
            answer: .init(authorization: .authorizedWhenInUse, accuracy: .reduced),
            temporaryFullAccuracyAnswer: .full
        )
        await store.currentLocationButtonTapped()

        await store.permission.confirmExplanation()

        XCTAssertEqual(permissionProvider.temporaryFullAccuracyRequestCount, 1)
        XCTAssertEqual(updates.startCount, 1, "ボタンを押し直さなくても始まる")
        XCTAssertTrue(store.isFollowing)
    }

    // MARK: - 精度不足（オーナー決定 1-a）

    func testReducedAccuracyGrantedTemporarilyStartsAcquisition() async {
        let (store, permissionProvider, updates, _) = makeStore(
            .init(authorization: .authorizedWhenInUse, accuracy: .reduced),
            temporaryFullAccuracyAnswer: .full
        )

        await store.currentLocationButtonTapped()

        XCTAssertEqual(permissionProvider.temporaryFullAccuracyRequestCount, 1)
        XCTAssertEqual(updates.startCount, 1)
    }

    func testReducedAccuracyDeclinedDoesNotStartAndShowsGuidance() async {
        let (store, permissionProvider, updates, _) = makeStore(
            .init(authorization: .authorizedWhenInUse, accuracy: .reduced),
            temporaryFullAccuracyAnswer: .reduced
        )

        await store.currentLocationButtonTapped()

        XCTAssertEqual(permissionProvider.temporaryFullAccuracyRequestCount, 1)
        XCTAssertEqual(updates.startCount, 0, "おおよその位置は使わない")
        XCTAssertEqual(store.permission.state, .reducedAccuracy)
        XCTAssertEqual(store.permission.guidance?.actions, [.openSettings, .chooseStartManually])
    }

    func testAccuracyBecomingReducedWhileTrackingStopsAndClearsDot() async {
        let (store, permissionProvider, updates, _) = makeStore()
        store.mapAppeared(contentBounds: campus)
        await store.currentLocationButtonTapped()
        store.handle(fix(onCampus))
        XCTAssertNotNil(store.fix)

        // 一時的な正確な位置の期限切れなど。
        permissionProvider.simulateChange(.init(authorization: .authorizedWhenInUse, accuracy: .reduced))
        store.permissionStateChanged(store.permission.state)

        XCTAssertEqual(store.phase, .idle)
        XCTAssertNil(store.fix)
        XCTAssertFalse(store.isFollowing)
        XCTAssertEqual(updates.stopCount, 1)
    }

    func testPermissionRevokedWhileTrackingStops() async {
        let (store, permissionProvider, _, _) = makeStore()
        await store.currentLocationButtonTapped()
        store.handle(fix(onCampus))

        permissionProvider.simulateChange(.init(authorization: .denied))
        store.permissionStateChanged(store.permission.state)

        XCTAssertEqual(store.phase, .idle)
        XCTAssertNil(store.fix)
    }

    // MARK: - 取得の成功と失敗

    func testFirstUsableFixStartsTrackingAndReportsSuccess() async {
        let (store, _, _, timer) = makeStore()
        store.mapAppeared(contentBounds: campus)
        await store.currentLocationButtonTapped()

        store.handle(fix(onCampus))

        XCTAssertEqual(store.phase, .tracking)
        XCTAssertEqual(store.fix?.coordinate, onCampus)
        XCTAssertEqual(timer.cancelCount, 1, "取得できたら待ち時間を取り消す")
        XCTAssertEqual(store.permission.state, .allowed)
    }

    func testInaccurateFixIsIgnored() async {
        let (store, _, _, _) = makeStore()
        await store.currentLocationButtonTapped()

        store.handle(fix(onCampus, accuracy: LocationAcquisitionSettings.provisional.maximumHorizontalAccuracy + 1))

        XCTAssertEqual(store.phase, .locating)
        XCTAssertNil(store.fix)
    }

    func testUnavailableEventAloneDoesNotFail() async {
        let (store, _, _, _) = makeStore()
        await store.currentLocationButtonTapped()

        store.handle(.unavailable)

        XCTAssertEqual(store.phase, .locating)
        XCTAssertNil(store.permission.guidance)
    }

    func testTimeoutWithoutFixReportsFailureWithRetry() async {
        let (store, _, updates, timer) = makeStore()
        await store.currentLocationButtonTapped()

        timer.fire()

        XCTAssertEqual(store.phase, .failed)
        XCTAssertFalse(store.isFollowing)
        XCTAssertEqual(updates.stopCount, 1)
        XCTAssertEqual(store.permission.state, .unavailable)
        XCTAssertEqual(store.permission.guidance?.actions, [.retry, .chooseStartManually])
    }

    func testRoutePreviewTriesPreciseLocationAfterMapAcquisitionTimedOut() async {
        let (store, permissionProvider, updates, timer) = makeStore()
        await store.currentLocationButtonTapped()
        timer.fire()
        store.mapDisappeared()
        let expected = LocationFix(coordinate: onCampus, horizontalAccuracy: 10, timestamp: .now)
        updates.previewFixResult = expected

        let result = await store.routePreviewFix()

        XCTAssertEqual(result, expected)
        XCTAssertEqual(updates.previewFixCount, 1)
        XCTAssertEqual(updates.startCount, 1)
        XCTAssertEqual(store.permission.state, .unavailable)
        XCTAssertFalse(store.isFollowing)
        XCTAssertEqual(permissionProvider.requestCount, 0)
    }

    func testRoutePreviewSkipsAcquisitionWhenPreciseLocationIsNoLongerAuthorized() async {
        let (store, permissionProvider, updates, timer) = makeStore()
        await store.currentLocationButtonTapped()
        timer.fire()
        store.mapDisappeared()
        let snapshots: [LocationPermissionSnapshot] = [
            .init(authorization: .authorizedWhenInUse, accuracy: .reduced),
            .init(authorization: .authorizedWhenInUse, servicesEnabled: false),
            .init(authorization: .denied)
        ]

        for snapshot in snapshots {
            permissionProvider.snapshot = snapshot
            let result = await store.routePreviewFix()
            XCTAssertNil(result)
        }
        XCTAssertEqual(updates.previewFixCount, 0)
        XCTAssertEqual(permissionProvider.temporaryFullAccuracyRequestCount, 0)
        XCTAssertEqual(permissionProvider.requestCount, 0)
    }

    func testRetryAfterFailureRestartsAcquisition() async {
        let (store, _, updates, timer) = makeStore()
        await store.currentLocationButtonTapped()
        timer.fire()

        store.permission.retryAcquisition()
        await store.pendingRetry?.value

        XCTAssertEqual(updates.startCount, 2)
        XCTAssertEqual(store.phase, .locating)
        XCTAssertTrue(store.isFollowing)
        XCTAssertEqual(store.permission.state, .allowed)

        store.handle(fix(onCampus))
        XCTAssertEqual(store.phase, .tracking)
        XCTAssertNil(store.permission.guidance)
    }

    func testStreamEndWhileTrackingFailsAndClearsDot() async {
        let (store, _, updates, _) = makeStore()
        await store.currentLocationButtonTapped()
        store.handle(fix(onCampus))

        store.handle(.ended)

        XCTAssertEqual(store.phase, .failed)
        XCTAssertNil(store.fix, "終わった配信の古い点を残さない")
        XCTAssertFalse(store.isFollowing)
        XCTAssertEqual(updates.stopCount, 1)
        XCTAssertEqual(store.permission.guidance?.actions, [.retry, .chooseStartManually])
    }

    func testButtonAfterStreamEndRestartsAcquisition() async {
        let (store, _, updates, _) = makeStore()
        await store.currentLocationButtonTapped()
        store.handle(fix(onCampus))
        store.handle(.ended)

        await store.currentLocationButtonTapped()

        XCTAssertEqual(updates.startCount, 2, "ボタンを押せば取得を始め直す")
        XCTAssertEqual(store.phase, .locating)
    }

    func testStreamEndWhileLocatingFailsImmediately() async {
        let (store, _, _, timer) = makeStore()
        await store.currentLocationButtonTapped()

        store.handle(.ended)

        XCTAssertEqual(store.phase, .failed)
        XCTAssertEqual(timer.cancelCount, 1)
        XCTAssertEqual(store.permission.state, .unavailable)
    }

    /// 失敗のあと Map を離れて戻った（phase は idle、権限側の失敗の記録は残る）。
    func testButtonAfterFailureAndLeavingMapRestartsAcquisition() async {
        let (store, _, updates, timer) = makeStore()
        await store.currentLocationButtonTapped()
        timer.fire()
        store.mapDisappeared()
        store.mapAppeared(contentBounds: campus)
        XCTAssertEqual(store.phase, .idle)
        XCTAssertEqual(store.permission.state, .unavailable)

        await store.currentLocationButtonTapped()

        XCTAssertEqual(updates.startCount, 2)
        XCTAssertEqual(store.phase, .locating)
        XCTAssertEqual(store.permission.state, .allowed)
        XCTAssertNil(store.permission.guidance)
    }

    func testButtonAfterFailureAndBackgroundRestartsAcquisition() async {
        let (store, _, updates, _) = makeStore()
        await store.currentLocationButtonTapped()
        store.handle(fix(onCampus))
        store.handle(.ended)
        store.stop()

        await store.currentLocationButtonTapped()

        XCTAssertEqual(updates.startCount, 2)
    }

    /// 一時的な正確な位置のダイアログを出している間にもう一度ボタンを押した。
    func testSecondTapWhileTemporaryAccuracyDialogIsShownIsIgnored() async {
        let permissionProvider = SuspendingTemporaryAccuracyProvider()
        let updates = StubLocationUpdatesProvider()
        let store = CurrentLocationStore(
            permission: LocationPermissionStore(provider: permissionProvider),
            updates: updates,
            timeoutScheduler: ManualTimeoutScheduler()
        )
        store.mapAppeared(contentBounds: campus)

        let firstTap = Task { await store.currentLocationButtonTapped() }
        while !permissionProvider.isWaiting { await Task.yield() }

        await store.currentLocationButtonTapped()
        XCTAssertNil(store.permission.guidance, "ダイアログの答えの前に精度不足の表示を出さない")

        permissionProvider.answer(.full)
        await firstTap.value

        XCTAssertEqual(permissionProvider.temporaryRequestCount, 1)
        XCTAssertEqual(updates.startCount, 1, "許可されたら取得を始める")
        XCTAssertEqual(store.phase, .locating)
    }

    func testTimeoutAfterTrackingIsIgnored() async {
        let (store, _, _, timer) = makeStore()
        await store.currentLocationButtonTapped()
        store.handle(fix(onCampus))

        timer.fire()

        XCTAssertEqual(store.phase, .tracking)
        XCTAssertNil(store.permission.guidance)
    }

    func testEventsAfterStopAreIgnored() async {
        let (store, _, _, _) = makeStore()
        await store.currentLocationButtonTapped()
        store.stop()

        store.handle(fix(onCampus))

        XCTAssertEqual(store.phase, .idle)
        XCTAssertNil(store.fix)
    }

    func testFixesCloserThanMinimumIntervalAreSkipped() async {
        let (store, _, _, _) = makeStore()
        await store.currentLocationButtonTapped()
        store.handle(fix(onCampus, at: 0))
        let moved = CampusMapCoordinate(latitude: onCampus.latitude + 0.0001, longitude: onCampus.longitude)

        store.handle(fix(moved, at: 0.4))
        XCTAssertEqual(store.fix?.coordinate, onCampus)

        store.handle(fix(moved, at: 1.2))
        XCTAssertEqual(store.fix?.coordinate, moved)
    }

    // MARK: - 追従（オーナー決定 3-a）

    func testFollowingMovesCameraWithEachFix() async {
        let (store, _, _, _) = makeStore()
        store.mapAppeared(contentBounds: campus)
        await store.currentLocationButtonTapped()

        store.handle(fix(onCampus, at: 0))
        XCTAssertEqual(store.cameraTarget?.coordinate, onCampus)

        let moved = CampusMapCoordinate(latitude: onCampus.latitude + 0.0002, longitude: onCampus.longitude)
        store.handle(fix(moved, at: 2))
        XCTAssertEqual(store.cameraTarget?.coordinate, moved)
    }

    func testUserPanStopsFollowingButKeepsDot() async {
        let (store, _, updates, _) = makeStore()
        store.mapAppeared(contentBounds: campus)
        await store.currentLocationButtonTapped()
        store.handle(fix(onCampus, at: 0))

        store.userMovedCamera()
        let moved = CampusMapCoordinate(latitude: onCampus.latitude + 0.0002, longitude: onCampus.longitude)
        store.handle(fix(moved, at: 2))

        XCTAssertFalse(store.isFollowing)
        XCTAssertNil(store.cameraTarget, "動かした地図を次の点で引き戻さない")
        XCTAssertEqual(store.fix?.coordinate, moved, "青い点は動き続ける")
        XCTAssertEqual(updates.stopCount, 0)
    }

    func testSelectingSpotStopsFollowing() async {
        let (store, _, _, _) = makeStore()
        await store.currentLocationButtonTapped()
        store.handle(fix(onCampus))

        store.cameraMovedToSpot()

        XCTAssertFalse(store.isFollowing)
        XCTAssertNil(store.cameraTarget)
    }

    func testTappingAgainResumesFollowingAndRecenters() async {
        let (store, _, updates, _) = makeStore()
        store.mapAppeared(contentBounds: campus)
        await store.currentLocationButtonTapped()
        store.handle(fix(onCampus))
        let first = store.cameraTarget
        store.userMovedCamera()

        await store.currentLocationButtonTapped()

        XCTAssertTrue(store.isFollowing)
        XCTAssertEqual(store.cameraTarget?.coordinate, onCampus)
        XCTAssertNotEqual(store.cameraTarget, first, "同じ位置でも移し直す")
        XCTAssertEqual(updates.startCount, 1, "取得中は始め直さない")
    }

    func testLeavingMapStopsAcquisitionAndDoesNotAutoRestart() async {
        let (store, _, updates, _) = makeStore()
        store.mapAppeared(contentBounds: campus)
        await store.currentLocationButtonTapped()
        store.handle(fix(onCampus))

        store.mapDisappeared()
        store.mapAppeared(contentBounds: campus)

        XCTAssertEqual(updates.stopCount, 1)
        XCTAssertEqual(updates.startCount, 1)
        XCTAssertEqual(store.phase, .idle)
        XCTAssertNil(store.fix)
        XCTAssertFalse(store.isFollowing)
    }

    // MARK: - 経路案内中は自動で取得と追従を始める（2026-12-12 決定）

    func testRouteGuidanceStartsAcquisitionAndFollowingWithoutButton() async {
        let (store, _, updates, _) = makeStore()

        await store.routeGuidanceShown(routeID: UUID())

        XCTAssertEqual(updates.startCount, 1)
        XCTAssertEqual(store.phase, .locating)
        XCTAssertTrue(store.isFollowing)
    }

    func testRouteGuidanceWhenNotAskedShowsExplanationOnlyForNewGuidance() async {
        let (store, _, updates, _) = makeStore(.init(authorization: .notDetermined))
        let routeID = UUID()

        await store.routeGuidanceShown(routeID: routeID)
        XCTAssertTrue(store.permission.isExplanationPresented)
        store.permission.deferExplanation()

        // 同じ案内で地図へ戻っても、説明を繰り返さない。
        await store.routeGuidanceShown(routeID: routeID)
        XCTAssertFalse(store.permission.isExplanationPresented)
        XCTAssertEqual(updates.startCount, 0)
    }

    func testRouteGuidanceWhenDeniedDoesNotShowGuidance() async {
        let (store, _, updates, _) = makeStore(.init(authorization: .denied))

        await store.routeGuidanceShown(routeID: UUID())

        XCTAssertEqual(updates.startCount, 0)
        XCTAssertEqual(store.phase, .idle)
        XCTAssertNil(store.permission.guidance, "案内を始めるたびに理由の表示を出さない（ボタンの斜線で知らせる）")
    }

    func testRouteGuidanceWhileMapHiddenDoesNothing() async {
        let (store, _, updates, _) = makeStore(mapShown: false)

        await store.routeGuidanceShown(routeID: UUID())

        XCTAssertEqual(updates.startCount, 0)
        XCTAssertFalse(store.isFollowing)
    }

    func testRouteGuidanceResumesAfterReturningToMapWhenAllowed() async {
        let (store, _, updates, _) = makeStore()
        let routeID = UUID()
        await store.routeGuidanceShown(routeID: routeID)
        store.handle(fix(onCampus))

        store.mapDisappeared()
        store.mapAppeared(contentBounds: campus)
        await store.routeGuidanceShown(routeID: routeID)

        XCTAssertEqual(updates.startCount, 2)
        XCTAssertTrue(store.isFollowing)
    }

    func testRouteGuidanceKeepsExistingFollowing() async {
        let (store, _, _, _) = makeStore()
        store.mapAppeared(contentBounds: campus)
        await store.currentLocationButtonTapped()
        store.handle(fix(onCampus))
        let target = store.cameraTarget

        await store.routeGuidanceShown(routeID: UUID())

        XCTAssertTrue(store.isFollowing)
        XCTAssertEqual(store.cameraTarget, target, "追従中なら置き直さない（利用者の縮尺を保つ）")
    }

    // MARK: - 構内の判定（オーナー決定 2-a）

    func testOffCampusShowsDotAndNoticeAndFollowsCamera() async {
        let (store, _, _, _) = makeStore()
        store.mapAppeared(contentBounds: campus)
        await store.currentLocationButtonTapped()

        store.handle(fix(offCampus))

        XCTAssertEqual(store.fix?.coordinate, offCampus, "構外でも青い点は出す")
        XCTAssertEqual(store.campusPresence, .offCampus)
        XCTAssertTrue(store.showsOffCampusNotice)
        XCTAssertTrue(store.isFollowing, "構外でも現在地へカメラを移して追従する")
        XCTAssertEqual(store.cameraTarget?.coordinate, offCampus)
    }

    func testWalkingOffCampusWhileFollowingKeepsFollowingAndShowsNotice() async {
        let (store, _, _, _) = makeStore()
        store.mapAppeared(contentBounds: campus)
        await store.currentLocationButtonTapped()
        store.handle(fix(onCampus, at: 0))
        XCTAssertTrue(store.isFollowing)

        store.handle(fix(offCampus, at: 5))

        XCTAssertTrue(store.isFollowing)
        XCTAssertEqual(store.cameraTarget?.coordinate, offCampus)
        XCTAssertTrue(store.showsOffCampusNotice)
    }

    func testReturnToCampusStopsFollowingAndIncrementsRevision() async {
        let (store, _, _, _) = makeStore()
        store.mapAppeared(contentBounds: campus)
        await store.currentLocationButtonTapped()
        store.handle(fix(offCampus, at: 0))
        XCTAssertTrue(store.isFollowing)
        XCTAssertEqual(store.returnToCampusRevision, 0)

        store.returnToCampus()

        XCTAssertFalse(store.isFollowing)
        XCTAssertNil(store.cameraTarget)
        XCTAssertEqual(store.returnToCampusRevision, 1)
        XCTAssertEqual(store.phase, .tracking)
        XCTAssertEqual(store.fix?.coordinate, offCampus)
        XCTAssertFalse(store.showsOffCampusNotice, "構内に戻る後は構外表示を消す")

        let moved = CampusMapCoordinate(latitude: offCampus.latitude + 0.0002, longitude: offCampus.longitude)
        store.handle(fix(moved, at: 2))
        XCTAssertNil(store.cameraTarget, "構内に戻したあとで新しい点が届いても引き戻さない")
        XCTAssertFalse(store.showsOffCampusNotice, "構外の点が届き続けても自動で再表示しない")

        await store.currentLocationButtonTapped()
        XCTAssertTrue(store.isFollowing)
        XCTAssertEqual(store.cameraTarget?.coordinate, moved)
        XCTAssertTrue(store.showsOffCampusNotice, "追従を再開したら構外表示を再び出す")
    }

    func testUserMovedCameraKeepsOffCampusNoticeAndReenteringCampusResetsDismissal() async {
        let (store, _, _, _) = makeStore()
        store.mapAppeared(contentBounds: campus)
        await store.currentLocationButtonTapped()
        store.handle(fix(offCampus, at: 0))
        XCTAssertTrue(store.showsOffCampusNotice)

        store.userMovedCamera()
        XCTAssertFalse(store.isFollowing)
        XCTAssertTrue(store.showsOffCampusNotice, "手動で地図を動かしただけでは構外表示を残す")

        store.returnToCampus()
        XCTAssertFalse(store.showsOffCampusNotice)

        store.handle(fix(onCampus, at: 2))
        XCTAssertFalse(store.showsOffCampusNotice)

        store.handle(fix(offCampus, at: 4))
        XCTAssertTrue(store.showsOffCampusNotice, "一度構内に入ってから再び構外へ出たときは再表示する")
    }

    func testWithinMarginCountsAsOnCampus() async {
        let (store, _, _, _) = makeStore()
        store.mapAppeared(contentBounds: campus)
        await store.currentLocationButtonTapped()
        // 南端から約 50 m（余白 100 m の内側）。
        let nearGate = CampusMapCoordinate(latitude: campus.minLatitude - 50 / 111_320, longitude: onCampus.longitude)

        store.handle(fix(nearGate))

        XCTAssertEqual(store.campusPresence, .onCampus)
        XCTAssertFalse(store.showsOffCampusNotice)
        XCTAssertEqual(store.cameraTarget?.coordinate, nearGate)
    }

    func testWithoutMapContentNoOffCampusCheck() async {
        let (store, _, _, _) = makeStore()
        store.mapAppeared(contentBounds: nil)
        await store.currentLocationButtonTapped()

        store.handle(fix(offCampus))

        XCTAssertEqual(store.campusPresence, .unknown)
        XCTAssertFalse(store.showsOffCampusNotice)
        XCTAssertTrue(store.isFollowing)
    }

    func testOffCampusNoticeOnlyWhileTracking() {
        let (store, _, _, _) = makeStore()
        store.mapAppeared(contentBounds: campus)

        XCTAssertEqual(store.campusPresence, .unknown)
        XCTAssertFalse(store.showsOffCampusNotice)
    }

    // MARK: - 構内の範囲・カメラ・文言

    func testExpandedBoundsAddsMarginInMeters() {
        let expanded = campus.expanded(byMeters: 100)
        let latitudeMeters = (campus.minLatitude - expanded.minLatitude) * 111_320
        let longitudeMeters = (campus.minLongitude - expanded.minLongitude) * 111_320
            * cos((campus.minLatitude + campus.maxLatitude) / 2 * .pi / 180)

        XCTAssertEqual(latitudeMeters, 100, accuracy: 0.5)
        XCTAssertEqual(longitudeMeters, 100, accuracy: 0.5)
        XCTAssertFalse(expanded.contains(CampusMapCoordinate(latitude: campus.minLatitude - 150 / 111_320, longitude: onCampus.longitude)))
    }

    func testCameraRegionKeepsUserZoomWhenCloser() throws {
        let content = CampusMapContent.offlineCheck
        let wide = try XCTUnwrap(CurrentLocationCamera.region(centeredOn: onCampus, in: content, visibleLatitudeDelta: 1))
        let close = try XCTUnwrap(CurrentLocationCamera.region(centeredOn: onCampus, in: content, visibleLatitudeDelta: 0.0002))

        XCTAssertEqual(wide.center, onCampus)
        XCTAssertLessThan(wide.latitudeDelta, 1, "広すぎる表示からは寄せる")
        XCTAssertEqual(close.latitudeDelta, 0.0002, "寄せた縮尺は保つ")
        XCTAssertNil(CurrentLocationCamera.region(
            centeredOn: onCampus,
            in: CampusMapContent(buildings: [], pins: []),
            visibleLatitudeDelta: nil
        ))
    }

    func testCameraRegionUsesUserZoomWhileFollowing() throws {
        let content = CampusMapContent.offlineCheck
        let zoomedOut = try XCTUnwrap(CurrentLocationCamera.region(
            centeredOn: onCampus, in: content, visibleLatitudeDelta: 1, userLatitudeDelta: 0.05
        ))

        XCTAssertEqual(zoomedOut.latitudeDelta, 0.05, "追従中に利用者が縮小した縮尺は、広くても寄せ直さない")
    }

    func testZoomKeepsFollowingWhileCurrentLocationIsVisible() {
        let visible = CampusMapFocus.Region(center: onCampus, latitudeDelta: 0.004, longitudeDelta: 0.002)

        XCTAssertTrue(CurrentLocationCamera.keepsFollowing(
            previousDistance: 1000, newDistance: 2000, visibleRegion: visible, current: onCampus
        ), "縮小")
        XCTAssertTrue(CurrentLocationCamera.keepsFollowing(
            previousDistance: 1000, newDistance: 500, visibleRegion: visible, current: onCampus
        ), "拡大")
    }

    func testPanOrZoomAwayStopsFollowing() {
        let visible = CampusMapFocus.Region(center: onCampus, latitudeDelta: 0.004, longitudeDelta: 0.002)
        let outside = CampusMapCoordinate(latitude: onCampus.latitude + 0.003, longitude: onCampus.longitude)

        XCTAssertFalse(CurrentLocationCamera.keepsFollowing(
            previousDistance: 1000, newDistance: 1010, visibleRegion: visible, current: onCampus
        ), "距離が変わらない操作（移動・回転）")
        XCTAssertFalse(CurrentLocationCamera.keepsFollowing(
            previousDistance: 1000, newDistance: 500, visibleRegion: visible, current: outside
        ), "現在地が画面の外へ出た拡大")
        XCTAssertFalse(CurrentLocationCamera.keepsFollowing(
            previousDistance: nil, newDistance: 500, visibleRegion: visible, current: onCampus
        ))
    }

    func testButtonAccessibilityValue() {
        XCTAssertEqual(CurrentLocationAccessibilityText.buttonValue(phase: .locating, isFollowing: true), "取得中")
        XCTAssertEqual(CurrentLocationAccessibilityText.buttonValue(phase: .tracking, isFollowing: true), "追従中")
        XCTAssertEqual(CurrentLocationAccessibilityText.buttonValue(phase: .tracking, isFollowing: false), "追従していません")
        XCTAssertEqual(CurrentLocationAccessibilityText.buttonValue(phase: .idle, isFollowing: false), "")
        XCTAssertEqual(CurrentLocationAccessibilityText.buttonValue(phase: .failed, isFollowing: false), "取得できませんでした")
        XCTAssertEqual(CurrentLocationAccessibilityText.offCampusTitle, "構内から離れています")
        XCTAssertEqual(CurrentLocationAccessibilityText.returnToCampusButtonTitle, "構内に戻る")
    }

    // MARK: - モック撤去

    /// 旧 Expo アプリの「現在地（仮）」のような固定の点を、どの状態でも置かない。
    func testNoPlaceholderLocationBeforeFix() async {
        let (store, _, _, timer) = makeStore()
        store.mapAppeared(contentBounds: campus)
        XCTAssertNil(store.fix)
        await store.currentLocationButtonTapped()
        XCTAssertNil(store.fix)
        timer.fire()
        XCTAssertNil(store.fix)
        XCTAssertNil(store.cameraTarget)
    }
}

// MARK: - Stubs

/// 一時的な正確な位置のダイアログの答えを、試験が `answer(_:)` を呼ぶまで返さない。
@MainActor
final class SuspendingTemporaryAccuracyProvider: LocationPermissionProviding {
    var onChange: (@MainActor (LocationPermissionSnapshot) -> Void)?
    private var snapshot = LocationPermissionSnapshot(authorization: .authorizedWhenInUse, accuracy: .reduced)
    private var continuation: CheckedContinuation<LocationPermissionSnapshot, Never>?
    private(set) var temporaryRequestCount = 0
    var isWaiting: Bool { continuation != nil }

    func currentSnapshot() async -> LocationPermissionSnapshot { snapshot }
    func requestWhenInUseAuthorization() async -> LocationPermissionSnapshot { snapshot }

    func requestTemporaryFullAccuracy() async -> LocationPermissionSnapshot {
        temporaryRequestCount += 1
        return await withCheckedContinuation { continuation = $0 }
    }

    func answer(_ accuracy: LocationAccuracy) {
        snapshot = LocationPermissionSnapshot(authorization: .authorizedWhenInUse, accuracy: accuracy)
        let pending = continuation
        continuation = nil
        pending?.resume(returning: snapshot)
    }
}

@MainActor
final class StubLocationUpdatesProvider: LocationUpdatesProviding {
    private(set) var startCount = 0
    private(set) var stopCount = 0
    private(set) var previewFixCount = 0
    var previewFixResult: LocationFix?

    func previewFix(settings: LocationAcquisitionSettings) async -> LocationFix? {
        previewFixCount += 1
        return previewFixResult
    }

    private(set) var onEvent: (@MainActor (LocationUpdateEvent) -> Void)?

    func start(settings: LocationAcquisitionSettings, onEvent: @escaping @MainActor (LocationUpdateEvent) -> Void) {
        startCount += 1
        self.onEvent = onEvent
    }

    func stop() {
        stopCount += 1
        onEvent = nil
    }
}

@MainActor
final class ManualTimeoutScheduler: LocationTimeoutScheduling {
    private(set) var scheduledDelays: [Duration] = []
    private(set) var cancelCount = 0
    private var pending: (@MainActor () -> Void)?

    func schedule(after delay: Duration, _ action: @escaping @MainActor () -> Void) -> @MainActor () -> Void {
        scheduledDelays.append(delay)
        pending = action
        return { [weak self] in
            self?.cancelCount += 1
            self?.pending = nil
        }
    }

    /// 待ち時間を切らす。
    func fire() {
        let action = pending
        pending = nil
        action?()
    }
}
