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

    func testUsesTwoColumnSettingsOnlyForRegularHorizontalWidth() {
        XCTAssertTrue(DuoLayoutPolicy.usesTwoColumnSettings(horizontalSizeClass: .regular))
        XCTAssertFalse(DuoLayoutPolicy.usesTwoColumnSettings(horizontalSizeClass: .compact))
        XCTAssertFalse(DuoLayoutPolicy.usesTwoColumnSettings(horizontalSizeClass: nil))
    }

    func testShowsCompactLiveBannerInSidebarPreventsDuplicateLiveControls() {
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

        // Unfolded with live call visible in split detail pane -> compact sidebar row
        XCTAssertTrue(DuoLayoutPolicy.showsCompactLiveBannerInSidebar(isSplit: true, hasActiveCall: true, presentedSheet: nil))
        XCTAssertTrue(DuoLayoutPolicy.showsCompactLiveBannerInSidebar(isSplit: true, hasActiveCall: true, presentedSheet: live))
        // Unfolded viewing historical call -> full active card stays available to return/act
        XCTAssertFalse(DuoLayoutPolicy.showsCompactLiveBannerInSidebar(isSplit: true, hasActiveCall: true, presentedSheet: historical))
        // Compact screen -> full active card always shown
        XCTAssertFalse(DuoLayoutPolicy.showsCompactLiveBannerInSidebar(isSplit: false, hasActiveCall: true, presentedSheet: nil))
        // No active call -> false
        XCTAssertFalse(DuoLayoutPolicy.showsCompactLiveBannerInSidebar(isSplit: true, hasActiveCall: false, presentedSheet: nil))
    }

    func testDefaultSplitCallAutoSelectsTopCallWhenIdleInSplitView() {
        let auth = CallAuthContext(contractorId: "c1", bearerToken: "tok", generation: 1)
        let first = CallRecord(
            id: "call-1",
            callerPhone: "+16505550187",
            callerName: "Maria Santos",
            timestamp: Date(),
            trustScore: 91,
            outcome: "voicemail",
            transcript: "Caller: Leak",
            voicemailURL: nil,
            callbackNumber: nil,
            readOnServer: false
        )
        let second = CallRecord(
            id: "call-2",
            callerPhone: "+16505550163",
            callerName: "Jake Thompson",
            timestamp: Date(),
            trustScore: 82,
            outcome: "voicemail",
            transcript: "Caller: Quote",
            voicemailURL: nil,
            callbackNumber: nil,
            readOnServer: false
        )
        let explicit = RootNavigationSheet.historicalDetail(
            HistoricalCallPresentationLease(auth: auth, callId: second.id, call: second)
        )

        XCTAssertEqual(
            DuoLayoutPolicy.defaultSplitCall(isSplit: true, presentedSheet: nil, hasActiveCall: false, visibleCalls: [first, second])?.id,
            "call-1"
        )
        XCTAssertNil(
            DuoLayoutPolicy.defaultSplitCall(isSplit: false, presentedSheet: nil, hasActiveCall: false, visibleCalls: [first, second])
        )
        XCTAssertNil(
            DuoLayoutPolicy.defaultSplitCall(isSplit: true, presentedSheet: explicit, hasActiveCall: false, visibleCalls: [first, second])
        )
        XCTAssertNil(
            DuoLayoutPolicy.defaultSplitCall(isSplit: true, presentedSheet: nil, hasActiveCall: true, visibleCalls: [first, second])
        )
        XCTAssertNil(
            DuoLayoutPolicy.defaultSplitCall(isSplit: true, presentedSheet: nil, hasActiveCall: false, visibleCalls: [])
        )
    }

    func testDisplayOutcomeDistinguishesAIScreenedFromRawVoicemail() {
        XCTAssertEqual(
            DuoLayoutPolicy.displayOutcome(outcome: "voicemail", voicemailURL: nil, hasMultiTurnMessage: true),
            .screened
        )
        XCTAssertEqual(
            DuoLayoutPolicy.displayOutcome(outcome: "voicemail", voicemailURL: "https://example.com/vm.mp3", hasMultiTurnMessage: true),
            .voicemail
        )
        XCTAssertEqual(
            DuoLayoutPolicy.displayOutcome(outcome: "voicemail", voicemailURL: nil, hasMultiTurnMessage: false),
            .voicemail
        )
        XCTAssertEqual(
            DuoLayoutPolicy.displayOutcome(outcome: "picked_up", voicemailURL: nil, hasMultiTurnMessage: false),
            .answered
        )
        XCTAssertEqual(
            DuoLayoutPolicy.displayOutcome(outcome: "spam", voicemailURL: nil, hasMultiTurnMessage: false),
            .blocked
        )
    }

    func testKevinTranscriptLabelMatchesActiveMode() {
        XCTAssertEqual(DuoLayoutPolicy.kevinTranscriptLabel(isPersonalMode: false), "KEVIN (RECEPTIONIST)")
        XCTAssertEqual(DuoLayoutPolicy.kevinTranscriptLabel(isPersonalMode: true), "KEVIN (ASSISTANT)")
    }
}
