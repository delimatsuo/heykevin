import SwiftUI

/// Stateful fake fetch provider for scripted screenshot fixtures (such as retry sequences).
final class FixtureFetchProvider: @unchecked Sendable {
    private var loadCount = 0
    private let lock = NSLock()

    func fetchCalls(for scenario: AppStoreScreenshotFixtures.Scenario) async throws -> [CallRecord] {
        let attempt = lock.withLock {
            loadCount += 1
            return loadCount
        }

        switch scenario {
        case .historyError:
            if attempt == 1 {
                throw NSError(
                    domain: "KevinPreview",
                    code: 1,
                    userInfo: [NSLocalizedDescriptionKey: String(localized: "Unable to load call history. Please check your connection.")]
                )
            }
            return AppStoreScreenshotFixtures.businessCallsList
        case .historyRetainedError:
            if attempt == 2 {
                throw NSError(
                    domain: "KevinPreview",
                    code: 1,
                    userInfo: [NSLocalizedDescriptionKey: String(localized: "Failed to refresh calls.")]
                )
            }
            return AppStoreScreenshotFixtures.businessCallsList
        case .history101:
            return AppStoreScreenshotFixtures.generate101CallsList()
        case .historyEmpty, .brazilUnavailable:
            return []
        case .businessLive, .businessRecents, .businessDetail, .businessKevin, .accountSettings,
             .connectedWithTranscript, .connectedEmpty, .longTranscript:
            return AppStoreScreenshotFixtures.businessCallsList
        case .personalLive, .personalRecents, .personalDetail, .personalKevin:
            return AppStoreScreenshotFixtures.personalCallsList
        }
    }
}

/// Deterministic, network-free App Store screenshot and review scenarios.
///
/// These fixtures are activated only by the Debug-only environment variable
/// `APP_STORE_SCREENSHOT_SCENARIO`. Production and Staging launches always use
/// the normal app root and live backend data.
enum AppStoreScreenshotFixtures {
    enum Scenario: String, CaseIterable {
        case businessLive = "business-live"
        case businessRecents = "business-recents"
        case businessDetail = "business-detail"
        case personalLive = "personal-live"
        case personalRecents = "personal-recents"
        case personalDetail = "personal-detail"
        case history101 = "history-101"
        case historyEmpty = "history-empty"
        case historyError = "history-error"
        case historyRetainedError = "history-retained-error"
        case businessKevin = "business-kevin"
        case personalKevin = "personal-kevin"
        case accountSettings = "account-settings"
        case connectedWithTranscript = "connected-with-transcript"
        case connectedEmpty = "connected-empty"
        case longTranscript = "long-transcript"
        case brazilUnavailable = "brazil-unavailable"

        var isBusiness: Bool {
            switch self {
            case .businessLive, .businessRecents, .businessDetail, .businessKevin, .history101, .historyEmpty, .historyError, .historyRetainedError, .accountSettings, .connectedWithTranscript, .connectedEmpty, .longTranscript:
                return true
            case .personalLive, .personalRecents, .personalDetail, .personalKevin, .brazilUnavailable:
                return false
            }
        }

        var title: String {
            switch self {
            case .businessLive:
                return "Every missed call can become a job"
            case .businessRecents, .history101:
                return "See which calls need you first"
            case .businessDetail:
                return "Call back with the whole story"
            case .personalLive:
                return "Know who's calling and why"
            case .personalRecents:
                return "Catch up on your time"
            case .personalDetail:
                return "Get the context before calling back"
            case .historyEmpty:
                return "Screened calls when you need them"
            case .historyError, .historyRetainedError:
                return "Reliable call history"
            case .businessKevin:
                return "Your 24/7 AI Business Receptionist"
            case .personalKevin:
                return "Personal call screening tailored to you"
            case .accountSettings:
                return "Complete control of your account"
            case .connectedWithTranscript:
                return "Pick up with full context"
            case .connectedEmpty:
                return "Connected live call"
            case .longTranscript:
                return "Live screening transcript"
            case .brazilUnavailable:
                return "Kevin no Brasil"
            }
        }

        var subtitle: String {
            switch self {
            case .businessLive:
                return "Kevin answers, qualifies the caller, and lets you take over live."
            case .businessRecents, .history101:
                return "Urgent jobs, caller details, and summaries in one place."
            case .businessDetail:
                return "Review what the customer needs before you return the call."
            case .personalLive:
                return "Kevin screens calls routed to your Kevin number."
            case .personalRecents:
                return "Review recent calls and their summaries."
            case .personalDetail:
                return "Read what the caller said."
            case .historyEmpty:
                return "Kevin screens callers and keeps your day distraction-free."
            case .historyError, .historyRetainedError:
                return "Clear error feedback with one-tap retry."
            case .businessKevin:
                return "Customize your knowledge base, intake questions, and business hours."
            case .personalKevin:
                return "Adjust spam sensitivity, smart interruption, and contact sync."
            case .accountSettings:
                return "Manage your plan, phone number, and preferences anytime."
            case .connectedWithTranscript:
                return "Screening transcript stays visible beside in-call controls."
            case .connectedEmpty:
                return "Clear call controls with honest transcript state."
            case .longTranscript:
                return "Review the full conversation while screening continues."
            case .brazilUnavailable:
                return "Estamos preparando o serviço para o Brasil."
            }
        }
    }

    static var scenario: Scenario? {
        #if DEBUG
        guard let value = ProcessInfo.processInfo.environment["APP_STORE_SCREENSHOT_SCENARIO"] else {
            return nil
        }
        return Scenario(rawValue: value)
        #else
        return nil
        #endif
    }

    static var isEnabled: Bool { scenario != nil }

    #if DEBUG
    static var isNativeUIReview: Bool {
        scenario != nil && ProcessInfo.processInfo.environment["KEVIN_NATIVE_UI_REVIEW"] == "1"
    }
    #else
    static var isNativeUIReview: Bool { false }
    #endif

    /// Fixed anchor time aligned to the 9:41 AM App Store status bar clock in the
    /// current calendar timezone so relative timestamps ("6m ago") and clock times
    /// ("9:35 AM") stay deterministic and never appear stale or in the future.
    static var now: Date {
        var comps = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        comps.hour = 9
        comps.minute = 41
        comps.second = 0
        return Calendar.current.date(from: comps) ?? Date()
    }

    static var seededCalls: [CallRecord] {
        guard let scenario else { return [] }
        switch scenario {
        case .history101:
            return generate101CallsList()
        case .historyEmpty, .historyError, .brazilUnavailable:
            return []
        case .historyRetainedError:
            return businessCallsList
        case .businessLive, .businessRecents, .businessDetail, .businessKevin, .accountSettings,
             .connectedWithTranscript, .connectedEmpty, .longTranscript:
            return businessCallsList
        case .personalLive, .personalRecents, .personalDetail, .personalKevin:
            return personalCallsList
        }
    }

    static var featuredCall: CallRecord {
        seededCalls.first ?? businessCallsList[0]
    }

    @MainActor
    static func makeHistoryModel() -> CallHistoryModel {
        let currentScenario = scenario ?? .businessRecents
        let provider = FixtureFetchProvider()

        return CallHistoryModel(
            authProvider: {
                AppState.shared.currentAuthContext()
            },
            fetchCalls: { _ in
                try await provider.fetchCalls(for: currentScenario)
            },
            markServerRead: { _, _ in },
            loadReadIds: { _ in [] },
            commitReadState: { ids, calls, _ in
                AppState.shared.readCallIds = ids
                AppState.shared.updateUnreadCount(calls: calls)
            },
            resetEffect: { _ in
                AppState.shared.readCallIds = []
                AppState.shared.unreadCallCount = 0
            },
            reauthEffect: { _ in },
            clock: { AppStoreScreenshotFixtures.now }
        )
    }

    @MainActor
    static func configure(_ appState: AppState) {
        guard let scenario else { return }

        UIView.setAnimationsEnabled(false)

        if scenario == .brazilUnavailable {
            appState.isOnboarded = false
            appState.contractorId = ""
            appState.subscriptionStatus = "none"
            appState.subscriptionTier = "none"
            appState.kevinNumber = ""
            appState.forwardingActivated = false
            appState.clearActiveCall()
            return
        }

        appState.isOnboarded = true
        appState.contractorId = "app-store-screenshot-fixture"
        appState.subscriptionStatus = "trial"
        appState.subscriptionTier = scenario.isBusiness ? "business" : "personal"
        appState.kevinNumber = "+16505550142"
        appState.forwardingActivated = true
        appState.userName = scenario.isBusiness ? "Alex Rivera" : "Alex"
        appState.businessName = scenario.isBusiness ? "Northside Plumbing" : ""
        appState.serviceType = scenario.isBusiness ? "Plumbing" : ""
        appState.mode = scenario.isBusiness ? "business" : "personal"
        appState.ringThroughContacts = true
        appState.readCallIds = Set(seededCalls.filter(\.readOnServer).map(\.id))
        appState.unreadCallCount = seededCalls.filter { appState.isCallUnread($0) }.count

        switch scenario {
        case .brazilUnavailable:
            break
        case .businessLive, .personalLive:
            let fixtureAuth = appState.currentAuthContext()
            appState.selectedTab = .recents
            appState.setActiveCall(
                callSid: "CA_APP_STORE_SCREENSHOT",
                callerPhone: scenario.isBusiness ? "+16505550187" : "+14155550126",
                callerName: scenario.isBusiness ? "Maria Santos" : "City Auto",
                authContext: fixtureAuth
            )
            appState.activeCallReason = scenario.isBusiness
                ? "Water heater leak · 418 Oak St"
                : "Service estimate · Later today"
            appState.callStartTime = now.addingTimeInterval(-137)
            appState.updateActiveCallTranscript(
                lines: liveTranscript(forBusiness: scenario.isBusiness),
                authContext: fixtureAuth,
                callSid: "CA_APP_STORE_SCREENSHOT"
            )
        case .connectedWithTranscript:
            let fixtureAuth = appState.currentAuthContext()
            appState.selectedTab = .recents
            appState.setActiveCall(
                callSid: "CA_APP_STORE_SCREENSHOT",
                callerPhone: "+16505550187",
                callerName: "Maria Santos",
                authContext: fixtureAuth
            )
            appState.activeCallReason = "Water heater leaking"
            appState.callStartTime = now.addingTimeInterval(-137)
            appState.updateActiveCallTranscript(
                lines: liveTranscript(forBusiness: true),
                authContext: fixtureAuth,
                callSid: "CA_APP_STORE_SCREENSHOT"
            )
            #if DEBUG
            CallManager.shared.adoptFakeConnectionForTesting(
                auth: fixtureAuth,
                callSid: "CA_APP_STORE_SCREENSHOT",
                callerName: "Maria Santos",
                callerPhone: "+16505550187",
                startTime: now.addingTimeInterval(-137)
            )
            #endif
        case .connectedEmpty:
            let fixtureAuth = appState.currentAuthContext()
            appState.selectedTab = .recents
            appState.setActiveCall(
                callSid: "CA_APP_STORE_SCREENSHOT",
                callerPhone: "+16505550187",
                callerName: "Maria Santos",
                authContext: fixtureAuth
            )
            appState.activeCallReason = ""
            appState.callStartTime = now.addingTimeInterval(-137)
            appState.updateActiveCallTranscript(
                lines: [],
                authContext: fixtureAuth,
                callSid: "CA_APP_STORE_SCREENSHOT"
            )
            #if DEBUG
            CallManager.shared.adoptFakeConnectionForTesting(
                auth: fixtureAuth,
                callSid: "CA_APP_STORE_SCREENSHOT",
                callerName: "Maria Santos",
                callerPhone: "+16505550187",
                startTime: now.addingTimeInterval(-137)
            )
            #endif
        case .longTranscript:
            let fixtureAuth = appState.currentAuthContext()
            appState.selectedTab = .recents
            appState.setActiveCall(
                callSid: "CA_APP_STORE_SCREENSHOT",
                callerPhone: "+16505550187",
                callerName: "Maria Santos",
                authContext: fixtureAuth
            )
            appState.callStartTime = now.addingTimeInterval(-137)
            appState.updateActiveCallTranscript(
                lines: longTranscriptLines(),
                authContext: fixtureAuth,
                callSid: "CA_APP_STORE_SCREENSHOT"
            )
        case .businessKevin, .personalKevin:
            appState.clearActiveCall()
            appState.selectedTab = .settings
        case .accountSettings:
            appState.clearActiveCall()
            appState.selectedTab = .settings
        case .businessRecents, .personalRecents, .businessDetail, .personalDetail,
             .history101, .historyEmpty, .historyError, .historyRetainedError:
            appState.clearActiveCall()
            appState.selectedTab = .recents
        }
        #if DEBUG
        if isNativeUIReview {
            if ProcessInfo.processInfo.environment["KEVIN_REVIEW_NOTIFICATION"] == "cold" {
                // Reproduce the state produced by a validated notification before root appearance.
                appState.selectedTab = .live
            }
        }
        #endif
    }

    #if DEBUG
    @MainActor static func appendReviewTranscript(_ state: AppState) {
        guard isNativeUIReview, scenario == .longTranscript, let lease = state.ownedActiveCallLease else { return }
        let count = state.transcriptLines.count + 1
        state.updateActiveCallTranscript(lines: state.transcriptLines + [TranscriptLine(text: "Caller: Newly appended live transcript update #\(count).")], lease: lease)
    }

    @MainActor static func openReviewNotification(_ state: AppState) async {
        guard isNativeUIReview, let lease = state.ownedActiveCallLease else { return }
        let coordinator = CallActionCoordinator(
            sendAction: { _, _, _, _, _ in throw URLError(.unsupportedURL) },
            getStatus: { auth, sid, _ in
                CallActionResult(callSid: sid, contractorId: auth.contractorId, operationId: "",
                    action: "", actionStatus: "ready", accessToken: nil, conferenceName: nil,
                    isActive: true, isUrgent: false, callerName: state.activeCallerName,
                    callerPhone: state.activeCallerPhone, transcript: state.transcriptLines.map(\.text).joined(separator: "\n"),
                    statusCode: 200, rawStatus: "ok", errorDetail: nil, screeningReason: state.activeCallReason)
            }, connect: { _, _, _, _ in false }, directAnswer: { _, _ in nil }, onMessage: { _ in }, navigationState: state)
        await AppDelegate.handleNotificationResponse(categoryIdentifier: "SCREENING_CALL",
            actionIdentifier: "READ_TRANSCRIPT_ACTION", userInfo: ["call_sid": lease.scope.callSid, "contractor_id": lease.auth.contractorId],
            authContext: lease.auth, currentAuth: { state.currentAuthContext() }, coordinator: coordinator)
    }
    #endif

    private static func liveTranscript(forBusiness: Bool) -> [TranscriptLine] {
        let lines: [String]
        if forBusiness {
            lines = [
                "Kevin: Thanks for calling Northside Plumbing. How can I help?",
                "Caller: My water heater is leaking and I need someone today.",
                "Kevin: I can help with that. What's the service address?",
                "Caller: 418 Oak Street. The leak is getting worse.",
                "Kevin: Got it. I'm alerting the team now.",
            ]
        } else {
            lines = [
                "Kevin: Hi, this is Kevin. Who's calling and what is this regarding?",
                "Caller: This is Sam from City Auto. I'm calling about the service estimate.",
                "Kevin: Thanks, Sam. Is this urgent, or can Alex call you back later today?",
                "Caller: Later today is fine. My number is 415-555-0126.",
            ]
        }
        return lines.map(TranscriptLine.init(text:))
    }

    private static func longTranscriptLines() -> [TranscriptLine] {
        let lines: [String] = [
            "Kevin: Thanks for calling Northside Plumbing. How can I help?",
            "Caller: Hi, I have a major leak under my kitchen sink.",
            "Kevin: I can definitely help schedule someone for that. What is the address?",
            "Caller: 742 Evergreen Terrace.",
            "Kevin: Is the water shut off currently, or is it actively running?",
            "Caller: We shut the main valve off under the sink so it is contained.",
            "Kevin: Great, that helps prevent additional damage.",
            "Caller: Do you have anyone available this afternoon?",
            "Kevin: I can take down your preferred time.",
            "Caller: Thank you, we also noticed low pressure in the upstairs bathroom.",
            "Kevin: I have noted the low pressure issue as well for the technician.",
            "Caller: Perfect. How soon will they arrive?",
            "Kevin: I cannot confirm a time, but I can pass your request along.",
            "Caller: Will they call before arriving?",
            "Kevin: I will include that request in your message.",
            "Caller: Sounds great. Can I provide gate instructions?",
            "Kevin: Absolutely, please provide the gate code.",
            "Caller: The gate code is #4821.",
            "Kevin: Gate code #4821 recorded.",
            "Caller: Appreciate your help with this.",
        ]
        return lines.map(TranscriptLine.init(text:))
    }

    static var businessCallsList: [CallRecord] {
        [
            CallRecord(
                id: "business-urgent",
                callerPhone: "+16505550187",
                callerName: "Maria Santos",
                timestamp: now.addingTimeInterval(-6 * 60),
                trustScore: 91,
                outcome: "voicemail",
                transcript: """
                Kevin: Thanks for calling Northside Plumbing. How can I help?
                Caller: My water heater is leaking and I need someone today.
                Kevin: What's the service address?
                Caller: 418 Oak Street. The leak is getting worse.
                """,
                voicemailURL: nil,
                callbackNumber: "+16505550187",
                readOnServer: false,
                tags: [.emergency, .sameDay]
            ),
            CallRecord(
                id: "business-install",
                callerPhone: "+16505550163",
                callerName: "Jake Thompson",
                timestamp: now.addingTimeInterval(-31 * 60),
                trustScore: 82,
                outcome: "voicemail",
                transcript: """
                Kevin: What can we help with?
                Caller: I'd like an estimate for a tankless water heater.
                Kevin: What is the best time to call you back?
                Caller: Any time after 2 PM works.
                """,
                voicemailURL: nil,
                callbackNumber: "+16505550163",
                readOnServer: false,
                tags: [.quote]
            ),
            CallRecord(
                id: "business-drain",
                callerPhone: "+16505550109",
                callerName: "Priya Shah",
                timestamp: now.addingTimeInterval(-96 * 60),
                trustScore: 88,
                outcome: "picked_up",
                transcript: """
                Kevin: How can we help today?
                Caller: Our kitchen sink keeps backing up.
                Kevin: Is there any active flooding?
                Caller: No flooding, but we'd like a visit this week.
                """,
                voicemailURL: nil,
                callbackNumber: "+16505550109",
                readOnServer: true,
                tags: [.serviceRequest]
            ),
            CallRecord(
                id: "business-follow-up",
                callerPhone: "+16505550144",
                callerName: "Daniel Kim",
                timestamp: now.addingTimeInterval(-4 * 60 * 60),
                trustScore: 96,
                outcome: "voicemail",
                transcript: """
                Kevin: What are you calling about?
                Caller: I'm following up on estimate 1042.
                Kevin: Is there a message for the team?
                Caller: Please confirm whether Friday still works.
                """,
                voicemailURL: nil,
                callbackNumber: "+16505550144",
                readOnServer: true,
                tags: [.routine]
            ),
            CallRecord(
                id: "business-spam",
                callerPhone: "+18885550199",
                callerName: "",
                timestamp: now.addingTimeInterval(-7 * 60 * 60),
                trustScore: 3,
                outcome: "spam",
                transcript: "Caller: Congratulations, your business has been selected.",
                voicemailURL: nil,
                callbackNumber: nil,
                readOnServer: true,
                tags: [.spam]
            ),
        ]
    }

    static var personalCallsList: [CallRecord] {
        [
            CallRecord(
                id: "personal-estimate",
                callerPhone: "+14155550126",
                callerName: "City Auto",
                timestamp: now.addingTimeInterval(-9 * 60),
                trustScore: 83,
                outcome: "voicemail",
                transcript: """
                Kevin: Who's calling and what is this regarding?
                Caller: This is Sam from City Auto about Alex's service estimate.
                Kevin: Can Alex call you back later today?
                Caller: Yes, later today is fine.
                """,
                voicemailURL: nil,
                callbackNumber: "+14155550126",
                readOnServer: false,
                tags: [.personal]
            ),
            CallRecord(
                id: "personal-delivery",
                callerPhone: "+14155550158",
                callerName: "Delivery Desk",
                timestamp: now.addingTimeInterval(-42 * 60),
                trustScore: 74,
                outcome: "voicemail",
                transcript: """
                Kevin: What can I help with?
                Caller: I need a gate code for today's delivery.
                Kevin: Can the delivery be left at the front desk?
                Caller: Yes, that works. I'll note the account.
                """,
                voicemailURL: nil,
                callbackNumber: "+14155550158",
                readOnServer: false,
                tags: [.sameDay]
            ),
            CallRecord(
                id: "personal-school",
                callerPhone: "+14155550171",
                callerName: "Riverside School",
                timestamp: now.addingTimeInterval(-2 * 60 * 60),
                trustScore: 93,
                outcome: "picked_up",
                transcript: """
                Kevin: Who's calling?
                Caller: This is Riverside School with a routine attendance update.
                Kevin: Would you like Alex to call back?
                Caller: No callback is needed. Thank you.
                """,
                voicemailURL: nil,
                callbackNumber: "+14155550171",
                readOnServer: true,
                tags: [.routine]
            ),
            CallRecord(
                id: "personal-pharmacy",
                callerPhone: "+14155550134",
                callerName: "Local Pharmacy",
                timestamp: now.addingTimeInterval(-5 * 60 * 60),
                trustScore: 89,
                outcome: "voicemail",
                transcript: """
                Kevin: What is this regarding?
                Caller: A prescription is ready for pickup.
                Kevin: Is a callback required?
                Caller: No, this is just a notification.
                """,
                voicemailURL: nil,
                callbackNumber: "+14155550134",
                readOnServer: true,
                tags: [.personal]
            ),
            CallRecord(
                id: "personal-spam",
                callerPhone: "+18005550198",
                callerName: "",
                timestamp: now.addingTimeInterval(-8 * 60 * 60),
                trustScore: 2,
                outcome: "spam",
                transcript: "Caller: Your vehicle warranty is about to expire.",
                voicemailURL: nil,
                callbackNumber: nil,
                readOnServer: true,
                tags: [.spam]
            ),
        ]
    }

    static func generate101CallsList() -> [CallRecord] {
        var records: [CallRecord] = []
        for i in 1...101 {
            let offsetHours = Double(i) * 6.0
            let timestamp = now.addingTimeInterval(-offsetHours * 3600)
            let isSpam = (i % 10 == 0)
            let isUnread = (i <= 5)
            let outcome = isSpam ? "spam" : ((i % 4 == 0) ? "picked_up" : "voicemail")
            let phone = String(format: "+1650555%04d", 1000 + i)
            let name = (i == 35) ? "Cedar Plumber" : (isSpam ? "" : "Customer \(i)")
            let transcript = (i == 35)
                ? "Kevin: Hello\nCaller: Hi, I am calling for the Cedar appointment regarding pipe repair.\nCaller: Please call me back."
                : (isSpam
                    ? "Caller: Automated promotion call."
                    : "Kevin: Hello\nCaller: Hi, I am calling regarding job order \(i).\nCaller: Please let me know when you are available.")
            records.append(
                CallRecord(
                    id: String(format: "CA_RECORD_%03d", i),
                    callerPhone: phone,
                    callerName: name,
                    timestamp: timestamp,
                    trustScore: isSpam ? 5 : 85,
                    outcome: outcome,
                    transcript: transcript,
                    voicemailURL: nil,
                    callbackNumber: phone,
                    readOnServer: !isUnread
                )
            )
        }
        return records
    }
}

struct AppStoreScreenshotRoot: View {
    @EnvironmentObject private var appState: AppState

    private var scenario: AppStoreScreenshotFixtures.Scenario {
        AppStoreScreenshotFixtures.scenario ?? .businessLive
    }

    var body: some View {
        #if DEBUG
        if AppStoreScreenshotFixtures.isNativeUIReview {
            if scenario == .brazilUnavailable {
                OnboardingView(
                    isRecoveryMode: false,
                    initialStep: .marketAvailability,
                    initialMarketCountryCode: "BR",
                    initialMarketAdmission: .unavailable(
                        message: String(localized: "Kevin is not yet available in Brazil. We are preparing the service.")
                    )
                )
                .environmentObject(appState)
            } else {
                ContentView()
                    .environmentObject(appState)
            }
        } else {
            marketingBody
        }
        #else
        marketingBody
        #endif
    }

    private var marketingBody: some View {
        AppStoreMarketingFrame(
            title: scenario.title,
            subtitle: scenario.subtitle,
            isBusiness: scenario.isBusiness
        ) {
            screenshotContent
        }
        .preferredColorScheme(.light)
        .background {
            LinearGradient(
                colors: scenario.isBusiness
                    ? [Color(red: 0.02, green: 0.12, blue: 0.28), Color(red: 0.02, green: 0.34, blue: 0.66)]
                    : [Color(red: 0.13, green: 0.08, blue: 0.30), Color(red: 0.40, green: 0.16, blue: 0.62)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
        }
    }

    @ViewBuilder
    private var screenshotContent: some View {
        switch scenario {
        case .businessLive, .personalLive, .businessRecents, .personalRecents,
             .history101, .historyEmpty, .historyError, .historyRetainedError,
             .businessKevin, .personalKevin, .accountSettings,
             .connectedWithTranscript, .connectedEmpty, .longTranscript:
            ContentView()
                .environmentObject(appState)
        case .brazilUnavailable:
            #if DEBUG
            OnboardingView(
                isRecoveryMode: false,
                initialStep: .marketAvailability,
                initialMarketCountryCode: "BR",
                initialMarketAdmission: .unavailable(
                    message: String(localized: "Kevin is not yet available in Brazil. We are preparing the service.")
                )
            )
            .environmentObject(appState)
            #else
            OnboardingView()
            .environmentObject(appState)
            #endif
        case .businessDetail, .personalDetail:
            NavigationStack {
                CallDetailView(
                    lease: HistoricalCallPresentationLease(
                        auth: appState.currentAuthContext(),
                        callId: AppStoreScreenshotFixtures.featuredCall.id,
                        call: AppStoreScreenshotFixtures.featuredCall
                    ),
                    historyModel: AppStoreScreenshotFixtures.makeHistoryModel()
                )
            }
            .environmentObject(appState)
        }
    }
}

private struct AppStoreMarketingFrame<Content: View>: View {
    let title: String
    let subtitle: String
    let isBusiness: Bool
    let content: Content

    init(
        title: String,
        subtitle: String,
        isBusiness: Bool,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.isBusiness = isBusiness
        self.content = content()
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                backgroundGradient
                    .ignoresSafeArea()

                Circle()
                    .fill(Color.white.opacity(0.10))
                    .frame(width: geometry.size.width * 0.95)
                    .blur(radius: 2)
                    .offset(x: geometry.size.width * 0.38, y: -geometry.size.height * 0.34)

                VStack(spacing: 18) {
                    VStack(spacing: 10) {
                        Text(title)
                            .font(.system(size: 36, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                            .minimumScaleFactor(0.78)
                            .lineLimit(2)

                        Text(subtitle)
                            .font(.system(size: 18, weight: .medium, design: .rounded))
                            .foregroundStyle(Color.white.opacity(0.84))
                            .multilineTextAlignment(.center)
                            .lineSpacing(3)
                            .lineLimit(3)
                    }
                    .padding(.horizontal, 12)

                    content
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color(.systemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 30, style: .continuous)
                                .stroke(Color.white.opacity(0.22), lineWidth: 1)
                        }
                        .shadow(color: .black.opacity(0.28), radius: 24, y: 10)
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)
                .padding(.bottom, 18)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                backgroundGradient
                    .ignoresSafeArea()
            }
        }
    }

    private var backgroundGradient: LinearGradient {
        LinearGradient(
            colors: isBusiness
                ? [Color(red: 0.02, green: 0.12, blue: 0.28), Color(red: 0.02, green: 0.34, blue: 0.66)]
                : [Color(red: 0.13, green: 0.08, blue: 0.30), Color(red: 0.40, green: 0.16, blue: 0.62)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}
