import XCTest
@testable import Nexus

/// 国土地理院の出典表記・表示条件・レイアウト余白の単体テスト（K-3 §4.1・§4.2、#26・#85）。
final class GSIAttributionTests: XCTestCase {
    // MARK: - 文言と承認番号（国地情使 第 652 号、2026-12-09 承認）

    /// 承認書の条件(1) の明示字句。一字一句・半角スペースの位置まで承認書どおりであること。
    private let requiredNotice = "測量法に基づく国土地理院長承認（使用）R 8JHs 652"

    func testApprovalNumberMatchesApprovalLetterExactly() {
        XCTAssertEqual(GSIAttribution.approvalNumber, "R 8JHs 652")
        XCTAssertEqual(GSIAttribution.requiredNotice, requiredNotice)
        // 半角スペースは「R」と「8」の間、「JHs」と「652」の間の 2 か所だけ。全角スペースは含めない。
        XCTAssertEqual(GSIAttribution.requiredNotice?.filter { $0 == " " }.count, 2)
        XCTAssertFalse(GSIAttribution.requiredNotice?.contains("\u{3000}") ?? true)
        // 承認番号は半角英数字と半角スペースだけで構成する（全角の「Ｒ」「８」などにしない）。
        XCTAssertTrue(GSIAttribution.approvalNumber?.allSatisfy(\.isASCII) ?? false)
    }

    func testMapNoticesContainRequiredNoticeVerbatim() {
        XCTAssertEqual(GSIAttribution.mapShortNotice, "建物：基盤地図情報を加工　\(requiredNotice)")
        XCTAssertTrue(GSIAttribution.mapShortNotice.contains(requiredNotice))
        XCTAssertTrue(GSIAttribution.mapShortNotice.hasSuffix(requiredNotice))
        XCTAssertEqual(GSIAttribution.routePreviewNotice, GSIAttribution.mapShortNotice)
        XCTAssertTrue(GSIAttribution.routePreviewNotice.contains(requiredNotice))
    }

    func testAboutParagraphsContainUsageRequiredNoticeAndModificationStatement() {
        XCTAssertEqual(GSIAttribution.aboutParagraphs, [
            "この地図の作成に当たっては、国土地理院長の承認を得て、同院の基盤地図情報（建築物の外周線・道路縁）を使用しました。",
            requiredNotice,
            "建物の形の一部は、基盤地図情報を基準に独自に測量して作成しました（基盤地図情報を加工して作成）。",
        ])
        // 明示字句は独立した 1 段落としてそのまま掲載する。
        XCTAssertTrue(GSIAttribution.aboutParagraphs.contains(requiredNotice))
        XCTAssertTrue(GSIAttribution.aboutParagraphs.joined().contains("独自に測量して作成"))
        XCTAssertFalse(GSIAttribution.aboutParagraphs.joined().contains("確認中"))
    }

    func testApprovalNumberKeepsInternalSpacesAndTrimsOnlyOuterWhitespace() {
        XCTAssertEqual(GSIAttribution.requiredNotice(approvalNumber: "  R 8JHs 652\n"), requiredNotice)
        XCTAssertEqual(
            GSIAttribution.mapShortNotice(approvalNumber: " R 8JHs 652 "),
            "建物：基盤地図情報を加工　\(requiredNotice)"
        )
        XCTAssertEqual(GSIAttribution.fullNoticeParagraphs(approvalNumber: " R 8JHs 652 "), GSIAttribution.aboutParagraphs)
    }

    func testBlankApprovalNumberFallsBackToNoticeWithoutFabricatedNumber() {
        for raw in [nil, "", "   ", "\n\t "] {
            XCTAssertNil(GSIAttribution.requiredNotice(approvalNumber: raw))
            XCTAssertEqual(GSIAttribution.mapShortNotice(approvalNumber: raw), "建物の出典：国土地理院")
            XCTAssertEqual(GSIAttribution.fullNoticeParagraphs(approvalNumber: raw), [
                "この地図の作成に当たっては、国土地理院の基盤地図情報（建築物の外周線・道路縁）を使用しました。",
                "建物の形の一部は、基盤地図情報を基準に独自に測量して作成しました。",
            ])
        }
    }

    func testAccessibilityLabelMatchesVisibleNotice() {
        XCTAssertEqual(GSIAttribution.accessibilityLabel(), GSIAttribution.mapShortNotice)
        XCTAssertTrue(GSIAttribution.accessibilityLabel().contains(requiredNotice))
    }

    // MARK: - 表示条件（地図表示中のみ常時表示）

    func testMapAttributionShowsOnlyWhenMapContentIsLoaded() {
        let loaded = MapContentState.loaded(CampusMapContent(buildings: [], pins: []))
        let hiddenStates: [MapContentState] = [
            .loading,
            .empty(MapContentStateMessage.notPublished),
            .empty(MapContentStateMessage.noMapInBundle),
            .failed(MapContentStateMessage.loadFailed),
            .failed(MapContentStateMessage.updateRequired),
            .failed(PublishedBundleSourceError.expiredMessage),
        ]

        XCTAssertTrue(GSIAttribution.showsMapAttribution(for: loaded))
        XCTAssertNil(MapSurfaceStateView.Kind(loaded))

        for state in hiddenStates {
            XCTAssertFalse(GSIAttribution.showsMapAttribution(for: state), "\(state)")
            XCTAssertNotNil(MapSurfaceStateView.Kind(state), "\(state)")
        }
    }

    // MARK: - 現在地ボタンとの余白

    func testTrailingPaddingReservesCurrentLocationButtonClearanceAcrossDynamicTypeSizes() {
        XCTAssertEqual(
            MapGSIAttributionView.trailingPadding(
                reservesCurrentLocationButtonSpace: false,
                currentLocationButtonDiameter: CurrentLocationButton.baseDiameter
            ),
            NexusTheme.spacing16
        )

        let regularDiameter = MapGSIAttributionView.currentLocationButtonDiameter(forScaledValue: CurrentLocationButton.baseDiameter)
        XCTAssertEqual(regularDiameter, 56)
        XCTAssertEqual(
            MapGSIAttributionView.trailingPadding(
                reservesCurrentLocationButtonSpace: true,
                currentLocationButtonDiameter: regularDiameter
            ),
            NexusTheme.spacing16 + 56 + NexusTheme.spacing12
        )

        // AX5 でも現在地ボタン上限 68pt と揃えて退避幅を確保する。
        let ax5Diameter = MapGSIAttributionView.currentLocationButtonDiameter(forScaledValue: 96)
        XCTAssertEqual(ax5Diameter, 68)
        XCTAssertEqual(
            MapGSIAttributionView.trailingPadding(
                reservesCurrentLocationButtonSpace: true,
                currentLocationButtonDiameter: ax5Diameter
            ),
            NexusTheme.spacing16 + 68 + NexusTheme.spacing12
        )
    }
}
