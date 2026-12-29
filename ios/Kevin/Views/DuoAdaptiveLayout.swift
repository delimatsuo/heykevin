import SwiftUI

/// Pure layout decisions for adaptive iPhone Duo and multi-window presentation.
/// Driven strictly by SwiftUI size classes and active fold/division reserved regions
/// rather than device idiom or hardcoded hardware dimensions.
enum DuoLayoutPolicy {
    static let readableContentMaxWidth: CGFloat = 560
    static let regularFormMaxWidth: CGFloat = 720
    static let compactTranscriptBubbleMaxWidth: CGFloat = 290
    static let compactInCallBubbleMaxWidth: CGFloat = 280
    static let regularTranscriptBubbleMaxWidth: CGFloat = 440

    /// Regular horizontal width (such as the unfolded iPhone Duo inner canvas)
    /// promotes the Calls journal to a two-column split workspace.
    static func usesSplitDetailPane(horizontalSizeClass: UserInterfaceSizeClass?) -> Bool {
        horizontalSizeClass == .regular
    }

    /// Regular horizontal width promotes the Kevin configuration tab from a stretched
    /// single-column form into a structured two-column dashboard.
    static func usesTwoColumnSettings(horizontalSizeClass: UserInterfaceSizeClass?) -> Bool {
        horizontalSizeClass == .regular
    }

    /// When a live call is already rendered in the unfolded split detail pane, the left
    /// sidebar collapses to a compact live-call status row so Pick up / Take a message
    /// controls are never duplicated side by side.
    static func showsCompactLiveBannerInSidebar(
        isSplit: Bool,
        hasActiveCall: Bool,
        presentedSheet: RootNavigationSheet?
    ) -> Bool {
        guard isSplit, hasActiveCall else { return false }
        switch presentedSheet {
        case nil, .liveCallDetail:
            return true
        case .historicalDetail, .unavailableNotification:
            return false
        }
    }

    /// Automatically selects the first visible call for the unfolded split detail pane
    /// whenever no explicit sheet or active live call is open, preventing a blank void.
    static func defaultSplitCall(
        isSplit: Bool,
        presentedSheet: RootNavigationSheet?,
        hasActiveCall: Bool,
        visibleCalls: [CallRecord]
    ) -> CallRecord? {
        guard isSplit, presentedSheet == nil, !hasActiveCall else { return nil }
        return visibleCalls.first
    }

    /// Distinguishes genuine fallback voicemails from multi-turn AI-screened conversations
    /// that did not record an audio voicemail file.
    enum CallDisplayOutcome: Equatable {
        case answered
        case screened
        case voicemail
        case ignored
        case blocked
    }

    static func displayOutcome(
        outcome: String,
        voicemailURL: String?,
        hasMultiTurnMessage: Bool
    ) -> CallDisplayOutcome {
        switch outcome {
        case "picked_up":
            return .answered
        case "voicemail":
            let hasAudio = !(voicemailURL?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
            if !hasAudio && hasMultiTurnMessage {
                return .screened
            }
            return .voicemail
        case "ignored", "declined":
            return .ignored
        case "spam", "blocked":
            return .blocked
        default:
            return .screened
        }
    }

    /// Matches Kevin's transcript speaker eyebrow to the active answering persona.
    static func kevinTranscriptLabel(isPersonalMode: Bool) -> String {
        isPersonalMode
            ? String(localized: "KEVIN (ASSISTANT)")
            : String(localized: "KEVIN (RECEPTIONIST)")
    }

    /// Posture-aware split layouts activate when the canvas is regular width
    /// or when an active hardware fold/division reserved region splits the display
    /// (such as half-folded tabletop posture).
    static func usesPostureSplit(
        horizontalSizeClass: UserInterfaceSizeClass?,
        hasActiveDivision: Bool
    ) -> Bool {
        horizontalSizeClass == .regular || hasActiveDivision
    }

    /// Scales transcript bubble width so dialogue stays readable on wide unfolded panes
    /// without regressing compact phone margins.
    static func transcriptBubbleMaxWidth(
        horizontalSizeClass: UserInterfaceSizeClass?,
        compactMaxWidth: CGFloat = compactTranscriptBubbleMaxWidth
    ) -> CGFloat {
        horizontalSizeClass == .regular ? regularTranscriptBubbleMaxWidth : compactMaxWidth
    }

    /// Whether a root navigation detail destination should be presented in a modal sheet
    /// rather than inline inside the Calls split detail column.
    /// Historical call selections belong to the Calls split pane on regular width and
    /// must not pop up as a modal sheet when switching to the Kevin tab.
    static func presentsDetailAsSheet(
        sheet: RootNavigationSheet?,
        horizontalSizeClass: UserInterfaceSizeClass?,
        selectedTab: FrontendTab
    ) -> Bool {
        guard let sheet else { return false }
        if !usesSplitDetailPane(horizontalSizeClass: horizontalSizeClass) {
            return true
        }
        if selectedTab == .calls {
            return false
        }
        switch sheet {
        case .liveCallDetail, .unavailableNotification:
            return true
        case .historicalDetail:
            return false
        }
    }
}

/// Adaptive primary/secondary container for iPhone Duo postures.
///
/// - On iOS 27.1+ when the window is regular width or has an active `.division`
///   reserved region (such as half-folded tabletop mode), wraps the panes in
///   SwiftUI's native `ArrangementView` with `.arrangementViewStyle(.split)` so
///   the system keeps both panes cleanly separated across the hinge.
/// - On iOS 17–26 regular width, falls back to a balanced horizontal split.
/// - On compact flat screens (standard iPhone or closed outer display), stacks
///   vertically with zero wasted space.
struct DuoSplitContainer<Primary: View, Secondary: View>: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    let horizontalRatio: CGFloat
    let verticalRatio: CGFloat
    let primary: (_ isSplit: Bool) -> Primary
    let secondary: (_ isSplit: Bool) -> Secondary

    init(
        horizontalRatio: CGFloat = 0.56,
        verticalRatio: CGFloat = 0.52,
        @ViewBuilder primary: @escaping (_ isSplit: Bool) -> Primary,
        @ViewBuilder secondary: @escaping (_ isSplit: Bool) -> Secondary
    ) {
        self.horizontalRatio = horizontalRatio
        self.verticalRatio = verticalRatio
        self.primary = primary
        self.secondary = secondary
    }

    var body: some View {
        if #available(iOS 27.1, *) {
            GeometryReader { proxy in
                let hasActiveDivision = !proxy.reservedRegions(kind: .division)
                    .filter(\.isActive)
                    .isEmpty
                let isSplit = DuoLayoutPolicy.usesPostureSplit(
                    horizontalSizeClass: horizontalSizeClass,
                    hasActiveDivision: hasActiveDivision
                )

                if isSplit {
                    ArrangementView {
                        primary(true)
                    } secondary: {
                        secondary(true)
                    }
                    .arrangementViewStyle(.split)
                    .splitArrangementLayoutRatio(
                        minHorizontal: 0.40,
                        idealHorizontal: horizontalRatio,
                        maxHorizontal: max(0.65, horizontalRatio),
                        minVertical: 0.42,
                        idealVertical: verticalRatio,
                        maxVertical: max(0.60, verticalRatio)
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    VStack(spacing: 0) {
                        primary(false)
                        secondary(false)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        } else {
            let isSplit = DuoLayoutPolicy.usesPostureSplit(
                horizontalSizeClass: horizontalSizeClass,
                hasActiveDivision: false
            )
            if isSplit {
                HStack(spacing: 0) {
                    primary(true)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    Divider()
                    secondary(true)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                VStack(spacing: 0) {
                    primary(false)
                    secondary(false)
                }
            }
        }
    }
}

/// Centers content within a readable measure on regular-width canvases
/// while staying edge-to-edge on compact displays.
struct DuoReadableWidthModifier: ViewModifier {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    let maxWidth: CGFloat

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: horizontalSizeClass == .regular ? maxWidth : .infinity)
            .frame(maxWidth: .infinity)
    }
}

/// Wraps a vertically centered step view in a `ScrollView` so it stays centered on tall
/// displays and scrolls cleanly without clipping on shorter outer displays or landscape panes.
struct DuoCenteredScrollContainer<Content: View>: View {
    let maxWidth: CGFloat
    let content: Content

    init(
        maxWidth: CGFloat = DuoLayoutPolicy.readableContentMaxWidth,
        @ViewBuilder content: () -> Content
    ) {
        self.maxWidth = maxWidth
        self.content = content()
    }

    var body: some View {
        GeometryReader { proxy in
            ScrollView(showsIndicators: false) {
                content
                    .duoReadableWidth(maxWidth)
                    .frame(minHeight: proxy.size.height, alignment: .center)
            }
        }
    }
}

extension View {
    func duoReadableWidth(_ maxWidth: CGFloat = DuoLayoutPolicy.readableContentMaxWidth) -> some View {
        modifier(DuoReadableWidthModifier(maxWidth: maxWidth))
    }
}
