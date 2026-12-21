import SwiftUI
import XCTest
@testable import Kevin

final class DuoAdaptiveLayoutTests: XCTestCase {

    func testUsesSplitDetailPaneOnlyForRegularHorizontalWidth() {
        XCTAssertTrue(DuoLayoutPolicy.usesSplitDetailPane(horizontalSizeClass: .regular))
        XCTAssertFalse(DuoLayoutPolicy.usesSplitDetailPane(horizontalSizeClass: .compact))
        XCTAssertFalse(DuoLayoutPolicy.usesSplitDetailPane(horizontalSizeClass: nil))
    }

    func testUsesPostureSplitActivatesOnRegularOrActiveFoldDivision() {
        XCTAssertTrue(DuoLayoutPolicy.usesPostureSplit(horizontalSizeClass: .regular, hasActiveDivision: false))
        XCTAssertTrue(DuoLayoutPolicy.usesPostureSplit(horizontalSizeClass: .regular, hasActiveDivision: true))
        XCTAssertTrue(DuoLayoutPolicy.usesPostureSplit(horizontalSizeClass: .compact, hasActiveDivision: true))
        XCTAssertFalse(DuoLayoutPolicy.usesPostureSplit(horizontalSizeClass: .compact, hasActiveDivision: false))
        XCTAssertFalse(DuoLayoutPolicy.usesPostureSplit(horizontalSizeClass: nil, hasActiveDivision: false))
    }

    func testPresentsDetailAsSheetAdaptsToSizeClassAndSelectedTab() {
        let auth = CallAuthContext(contractorId: "c1", bearerToken: "tok", generation: 1)
        let scope = CallLifecycleSnapshot(callSid: "CA123", revision: 1)
        let call = CallRecord(
            id: "CA123",
            callerPhone: "+16505551234",
            callerName: "Jane Doe",
            timestamp: Date(),
            trustScore: 50,
            outcome: "screened",
            transcript: "Caller: Hi",
            voicemailURL: nil,
            callbackNumber: nil,
            readOnServer: false
        )
        let historical = RootNavigationSheet.historicalDetail(
            HistoricalCallPresentationLease(auth: auth, callId: call.id, call: call)
        )
        let live = RootNavigationSheet.liveCallDetail(
            CallPresentationLease(auth: auth, scope: scope)
        )
        let unavailable = RootNavigationSheet.unavailableNotification(
            callSid: "CA999",
            message: "Gone",
            auth: auth
        )

        XCTAssertFalse(DuoLayoutPolicy.presentsDetailAsSheet(sheet: nil, horizontalSizeClass: .compact, selectedTab: .calls))
        XCTAssertTrue(DuoLayoutPolicy.presentsDetailAsSheet(sheet: historical, horizontalSizeClass: .compact, selectedTab: .calls))
        XCTAssertTrue(DuoLayoutPolicy.presentsDetailAsSheet(sheet: historical, horizontalSizeClass: .compact, selectedTab: .kevin))
        XCTAssertFalse(DuoLayoutPolicy.presentsDetailAsSheet(sheet: historical, horizontalSizeClass: .regular, selectedTab: .calls))
        // Historical selection in Calls split pane must NOT pop a modal sheet on Kevin tab
        XCTAssertFalse(DuoLayoutPolicy.presentsDetailAsSheet(sheet: historical, horizontalSizeClass: .regular, selectedTab: .kevin))
        // Live call or unavailable notification triggered from Kevin tab still opens modal sheet
        XCTAssertFalse(DuoLayoutPolicy.presentsDetailAsSheet(sheet: live, horizontalSizeClass: .regular, selectedTab: .calls))
        XCTAssertTrue(DuoLayoutPolicy.presentsDetailAsSheet(sheet: live, horizontalSizeClass: .regular, selectedTab: .kevin))
        XCTAssertTrue(DuoLayoutPolicy.presentsDetailAsSheet(sheet: unavailable, horizontalSizeClass: .regular, selectedTab: .kevin))
    }

    func testTranscriptBubbleMaxWidthScalesForRegularWidth() {
        XCTAssertEqual(
            DuoLayoutPolicy.transcriptBubbleMaxWidth(horizontalSizeClass: .compact),
            DuoLayoutPolicy.compactTranscriptBubbleMaxWidth
        )
        XCTAssertEqual(
            DuoLayoutPolicy.transcriptBubbleMaxWidth(
                horizontalSizeClass: .compact,
                compactMaxWidth: DuoLayoutPolicy.compactInCallBubbleMaxWidth
            ),
            DuoLayoutPolicy.compactInCallBubbleMaxWidth
        )
        XCTAssertEqual(
            DuoLayoutPolicy.transcriptBubbleMaxWidth(horizontalSizeClass: .regular),
            DuoLayoutPolicy.regularTranscriptBubbleMaxWidth
        )
    }

    func testKnowledgeEditorBlocksSaveWhileInlineDraftAwaitsReview() {
        XCTAssertTrue(
            KnowledgeEditorView.canSave(
                isSaving: false,
                isRecording: false,
                isTranscribing: false,
                hasPendingDraft: false,
                isFixtureMode: false
            )
        )
        XCTAssertFalse(
            KnowledgeEditorView.canSave(
                isSaving: false,
                isRecording: false,
                isTranscribing: false,
                hasPendingDraft: true,
                isFixtureMode: false
            )
        )
        XCTAssertFalse(
            KnowledgeEditorView.canSave(
                isSaving: true,
                isRecording: false,
                isTranscribing: false,
                hasPendingDraft: false,
                isFixtureMode: false
            )
        )
    }

    func testMainBundleSupportsLandscapeForUnfoldedDuo() {
        let orientations = Bundle.main.object(forInfoDictionaryKey: "UISupportedInterfaceOrientations") as? [String] ?? []
        XCTAssertTrue(orientations.contains("UIInterfaceOrientationPortrait"))
        XCTAssertTrue(orientations.contains("UIInterfaceOrientationLandscapeLeft"))
        XCTAssertTrue(orientations.contains("UIInterfaceOrientationLandscapeRight"))
    }
}
