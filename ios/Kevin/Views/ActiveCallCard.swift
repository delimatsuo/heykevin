import SwiftUI

/// Active call card displayed at the top of the Calls tab, following the app's appearance.
/// Backed by the actual live transcript, coordinator states, and an immutable presentation lease.
struct ActiveCallCard: View {
    @EnvironmentObject var appState: AppState
    @ObservedObject var coordinator = CallActionCoordinator.shared
    let lease: CallPresentationLease
    var onOpenLive: ((CallPresentationLease) -> Void)? = nil

    var body: some View {
        let currentAuth = appState.currentAuthContext()
        let currentScope = appState.callLifecycleSnapshot

        if lease.isValid(auth: currentAuth, scope: currentScope) {
            let sid = lease.scope.callSid

            VStack(alignment: .leading, spacing: HKSpace.md) {
                // Status, Elapsed Header, and View Live Control
                HStack(spacing: 8) {
                    if appState.callIgnored || coordinator.isTakingMessage(for: sid) {
                        HKStatusDot(color: .hkOrange, size: 8)
                        Text(String(localized: "Taking a message"))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.hkOrange)
                    } else if coordinator.isDeclinePending(for: sid) {
                        ProgressView()
                            .tint(Color.hkInk)
                            .scaleEffect(0.7)
                        Text(String(localized: "Requesting a message"))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.hkOrange)
                    } else if coordinator.isAcceptPending(for: sid) {
                        ProgressView()
                            .tint(Color.hkInk)
                            .scaleEffect(0.7)
                        Text(String(localized: "Connecting"))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.hkGreen)
                    } else {
                        HKPulseDot(color: .hkGreen, size: 7)
                        Text(String(localized: "Live"))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.hkGreen)
                    }

                    if coordinator.isUrgent(for: sid) {
                        Text(String(localized: "Urgent"))
                            .font(.caption2.weight(.bold))
                            .tracking(0.6)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.hkRed, in: RoundedRectangle(cornerRadius: 4))
                    }

                    Spacer()

                    TimelineView(.periodic(from: .now, by: 1.0)) { _ in
                        Text(formattedElapsed)
                            .font(.subheadline.weight(.medium))
                            .monospacedDigit()
                            .foregroundStyle(Color.hkInkSecondary)
                    }
                }
                .accessibilityElement(children: .combine)

                // Caller Identity
                VStack(alignment: .leading, spacing: HKSpace.sm) {
                    HStack(spacing: HKSpace.md) {
                        HKAvatar(
                            name: appState.activeCallerName,
                            phone: appState.activeCallerPhone,
                            size: 42
                        )

                        VStack(alignment: .leading, spacing: 2) {
                            Text(callerDisplayName)
                                .font(.headline)
                                .foregroundStyle(Color.hkInk)
                                .fixedSize(horizontal: false, vertical: true)

                            Text(callerSubtitle)
                                .font(.subheadline)
                                .foregroundStyle(Color.hkInkSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    // Visible 'View live call' control
                    Button {
                        let auth = appState.currentAuthContext()
                        let scope = appState.callLifecycleSnapshot
                        guard lease.isValid(auth: auth, scope: scope) else { return }
                        onOpenLive?(lease)
                    } label: {
                        HStack(spacing: 4) {
                            Text(String(localized: "View live call"))
                                .font(.subheadline.weight(.semibold))
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.bold))
                        }
                        .foregroundStyle(Color.hkCobalt)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .frame(minHeight: 44)
                        .background(Color.hkInk.opacity(0.08), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("call.viewLive")
                }

                // Live Transcript Excerpt (prefer what the caller said so the user can triage immediately)
                if let latestLine = latestCallerOrTranscriptLine {
                    Text(latestLine)
                        .font(.subheadline)
                        .foregroundStyle(Color.hkInk)
                        .lineLimit(2)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.hkWarmCanvas, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(Color.hkDivider, lineWidth: 1)
                        )
                }

                // Coordinator Error Message
                if let errorMsg = coordinator.errorMessage(for: sid) {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.circle.fill")
                            .foregroundStyle(.red)
                        Text(errorMsg)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }

                // Actions
                if coordinator.canCheckStatus(for: sid) {
                    Button(String(localized: "Check status")) {
                        Task {
                            #if DEBUG
                            if AppStoreScreenshotFixtures.isEnabled { return }
                            #endif
                            let auth = appState.currentAuthContext()
                            let scope = appState.callLifecycleSnapshot
                            guard lease.isValid(auth: auth, scope: scope) else { return }
                            _ = await coordinator.checkStatus(callSid: sid)
                        }
                    }
                    .buttonStyle(HKSecondaryButtonStyle(tint: .hkCobalt))
                    .disabled(AppStoreScreenshotFixtures.isEnabled)
                    .accessibilityIdentifier("call.checkStatus")
                }

                if appState.callIgnored || coordinator.isTakingMessage(for: sid) {
                    Button {
                        let auth = appState.currentAuthContext()
                        let scope = appState.callLifecycleSnapshot
                        if lease.isValid(auth: auth, scope: scope) {
                            appState.clearActiveCall()
                            StoreReviewManager.shared.incrementScreenedCallCount()
                            StoreReviewManager.shared.requestReviewIfEligible()
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "xmark")
                                .font(.subheadline.weight(.semibold))
                            Text(String(localized: "Dismiss"))
                                .font(.headline)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                    .tint(.primary)
                    .accessibilityIdentifier("call.dismiss")
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 10) {
                            pickupButton(sid: sid)
                            messageButton(sid: sid)
                        }

                        VStack(spacing: 10) {
                            pickupButton(sid: sid)
                            messageButton(sid: sid)
                        }
                    }
                }
            }
            .padding(HKSpace.lg)
            .background(
                RoundedRectangle(cornerRadius: HKRadius.card, style: .continuous)
                    .fill(Color.hkCallSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: HKRadius.card, style: .continuous)
                    .stroke(Color.hkDivider, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.05), radius: 10, y: 4)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("call.activeCard")
        } else {
            EmptyView()
        }
    }

    private func pickupButton(sid: String) -> some View {
        Button {
            Task {
                #if DEBUG
                if AppStoreScreenshotFixtures.isEnabled { return }
                #endif
                let auth = appState.currentAuthContext()
                let scope = appState.callLifecycleSnapshot
                guard lease.isValid(auth: auth, scope: scope) else { return }
                _ = await coordinator.pickUp(callSid: sid, authContext: lease.auth)
            }
        } label: {
            HStack(spacing: 6) {
                if coordinator.isAcceptPending(for: sid) {
                    ProgressView()
                        .tint(.white)
                } else {
                    Image(systemName: "phone.fill")
                        .font(.system(size: 16, weight: .semibold))
                }
                Text(String(localized: "Pick up"))
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
            }
        }
        .buttonStyle(CallActionPrimaryButtonStyle())
        .disabled(AppStoreScreenshotFixtures.isEnabled || coordinator.isActionPending(for: sid))
        .accessibilityIdentifier("call.pickup")
    }

    private func messageButton(sid: String) -> some View {
        Button {
            Task {
                #if DEBUG
                if AppStoreScreenshotFixtures.isEnabled { return }
                #endif
                let auth = appState.currentAuthContext()
                let scope = appState.callLifecycleSnapshot
                guard lease.isValid(auth: auth, scope: scope) else { return }
                _ = await coordinator.takeMessage(callSid: sid, authContext: lease.auth)
            }
        } label: {
            HStack(spacing: 6) {
                if coordinator.isDeclinePending(for: sid) {
                    ProgressView()
                        .tint(Color.hkInk)
                        .scaleEffect(0.8)
                } else {
                    Image(systemName: "text.bubble.fill")
                        .font(.system(size: 15, weight: .semibold))
                }
                Text(String(localized: "Take a message"))
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .buttonStyle(CallActionSecondaryButtonStyle())
        .disabled(AppStoreScreenshotFixtures.isEnabled || coordinator.isActionPending(for: sid))
        .accessibilityIdentifier("call.message")
    }

    private var callerDisplayName: String {
        let name = appState.activeCallerName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty { return name }
        let phone = appState.activeCallerPhone.trimmingCharacters(in: .whitespacesAndNewlines)
        return phone.isEmpty ? String(localized: "Unknown Caller") : PhoneFormatter.format(phone)
    }

    private var callerSubtitle: String {
        let reason = appState.activeCallReason.trimmingCharacters(in: .whitespacesAndNewlines)
        if !reason.isEmpty { return reason }
        if !appState.activeCallerName.isEmpty {
            return PhoneFormatter.format(appState.activeCallerPhone)
        }
        return String(localized: "Kevin is screening")
    }

    private var latestCallerOrTranscriptLine: String? {
        if let callerLine = appState.transcriptLines.last(where: { $0.text.hasPrefix("Caller:") })?.text,
           !callerLine.isEmpty {
            return callerLine
        }
        guard let line = appState.transcriptLines.last?.text, !line.isEmpty else { return nil }
        return line
    }

    private var formattedElapsed: String {
        #if DEBUG
        if AppStoreScreenshotFixtures.isEnabled {
            return "2:17"
        }
        #endif
        guard let start = appState.callStartTime else { return "0:00" }
        let elapsed = max(0, Date().timeIntervalSince(start))
        let minutes = Int(elapsed) / 60
        let seconds = Int(elapsed) % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
}

/// Compact live-call status row used in the unfolded split sidebar when the right pane
/// is already showing the live transcript and Pick up / Take a message controls.
struct CompactSplitLiveCallRow: View {
    @EnvironmentObject var appState: AppState
    @ObservedObject var coordinator = CallActionCoordinator.shared
    let lease: CallPresentationLease
    var onOpenLive: ((CallPresentationLease) -> Void)? = nil

    var body: some View {
        let currentAuth = appState.currentAuthContext()
        let currentScope = appState.callLifecycleSnapshot

        if lease.isValid(auth: currentAuth, scope: currentScope) {
            let sid = lease.scope.callSid
            Button {
                let auth = appState.currentAuthContext()
                let scope = appState.callLifecycleSnapshot
                guard lease.isValid(auth: auth, scope: scope) else { return }
                onOpenLive?(lease)
            } label: {
                HStack(spacing: 12) {
                    HKAvatar(
                        name: appState.activeCallerName,
                        phone: appState.activeCallerPhone,
                        size: 40
                    )

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            HKPulseDot(color: .hkGreen, size: 7)
                            Text(String(localized: "LIVE SCREENING"))
                                .font(.system(size: 10, weight: .bold))
                                .tracking(0.5)
                                .foregroundStyle(Color.hkGreen)
                            Spacer(minLength: 4)
                            TimelineView(.periodic(from: .now, by: 1.0)) { _ in
                                Text(formattedElapsed)
                                    .font(.caption.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(Color.hkForest)
                            }
                        }

                        Text(callerDisplayName)
                            .font(.system(size: 15.5, weight: .bold))
                            .foregroundStyle(Color.hkInk)
                            .lineLimit(1)
                            .truncationMode(.tail)

                        Text(callerBrief)
                            .font(.system(size: 12.5))
                            .foregroundStyle(Color.hkInkSecondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
                .padding(13)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color(red: 0.949, green: 0.976, blue: 0.958))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Color.hkForest.opacity(0.55), lineWidth: 1.5)
                )
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("call.activeCard")
            .accessibilityHint(coordinator.isTakingMessage(for: sid) ? String(localized: "Taking a message") : String(localized: "Live screening active in detail pane"))
        } else {
            EmptyView()
        }
    }

    private var callerDisplayName: String {
        let name = appState.activeCallerName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty { return name }
        let phone = appState.activeCallerPhone.trimmingCharacters(in: .whitespacesAndNewlines)
        return phone.isEmpty ? String(localized: "Unknown Caller") : PhoneFormatter.format(phone)
    }

    private var callerBrief: String {
        let reason = appState.activeCallReason.trimmingCharacters(in: .whitespacesAndNewlines)
        if !reason.isEmpty { return reason }
        if let callerLine = appState.transcriptLines.last(where: { $0.text.hasPrefix("Caller:") })?.text {
            return callerLine.replacingOccurrences(of: "Caller: ", with: "")
        }
        return String(localized: "Viewing live transcript →")
    }

    private var formattedElapsed: String {
        #if DEBUG
        if AppStoreScreenshotFixtures.isEnabled { return "2:17" }
        #endif
        guard let start = appState.callStartTime else { return "0:00" }
        let elapsed = max(0, Date().timeIntervalSince(start))
        return String(format: "%d:%02d", Int(elapsed) / 60, Int(elapsed) % 60)
    }
}

/// Compact return to call banner for Kevin tab and Account sheet.
struct CompactReturnToCallCard: View {
    @EnvironmentObject var appState: AppState
    let lease: CallPresentationLease
    let onTap: (CallPresentationLease) -> Void

    var body: some View {
        let auth = appState.currentAuthContext()
        let scope = appState.callLifecycleSnapshot

        if lease.isValid(auth: auth, scope: scope) {
            Button {
                let currentAuth = appState.currentAuthContext()
                let currentScope = appState.callLifecycleSnapshot
                guard lease.isValid(auth: currentAuth, scope: currentScope) else { return }
                onTap(lease)
            } label: {
                HStack(spacing: 10) {
                    HKPulseDot(color: .hkGreen, size: 6)

                    Text(String(localized: "Active Call in Progress"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.hkInk)

                    Spacer()

                    HStack(spacing: 4) {
                        Text(String(localized: "Return to call"))
                            .font(.subheadline.weight(.medium))
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(Color.hkCobalt)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.hkCallSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Color.hkDivider, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("call.return")
        } else {
            EmptyView()
        }
    }
}

/// Full live call transcript detail view presenting the real-time transcript, caller identity,
/// coordinator states, and live action buttons.
struct LiveCallDetailView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ObservedObject var coordinator = CallActionCoordinator.shared
    @State private var visibleTranscriptIndex: Int?
    let lease: CallPresentationLease
    var onDone: (() -> Void)? = nil

    var body: some View {
        let currentAuth = appState.currentAuthContext()
        let currentScope = appState.callLifecycleSnapshot

        if lease.isValid(auth: currentAuth, scope: currentScope) {
            let sid = lease.scope.callSid

            DuoSplitContainer(horizontalRatio: 0.62, verticalRatio: 0.68) { _ in
                VStack(spacing: 0) {
                    // Header Strip
                    liveHeaderStrip(sid: sid)

                    // Scrollable Live Transcript
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(spacing: 12) {
                                if appState.transcriptLines.isEmpty {
                                    VStack(spacing: 8) {
                                        ProgressView()
                                            .padding(.top, 32)
                                        Text(String(localized: "Listening to conversation…"))
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                    }
                                    .frame(maxWidth: .infinity)
                                } else {
                                    ForEach(Array(appState.transcriptLines.enumerated()), id: \.offset) { idx, line in
                                        TranscriptBubble(text: line.text)
                                            .id(idx)
                                    }
                                }

                            }
                            .scrollTargetLayout()
                            .padding(.horizontal, 16)
                            .padding(.top, 16)
                            .padding(.bottom, 20)
                        }
                        .scrollPosition(id: $visibleTranscriptIndex, anchor: .bottom)
                        .onAppear {
                            if let saved = visibleTranscriptIndex,
                               saved < appState.transcriptLines.count {
                                proxy.scrollTo(saved, anchor: .bottom)
                            } else if !appState.transcriptLines.isEmpty {
                                proxy.scrollTo(appState.transcriptLines.count - 1, anchor: .bottom)
                            }
                        }
                        .onChange(of: appState.transcriptLines.count) { oldCount, newCount in
                            // The old visible row records where the reader was before the append.
                            if newCount > 0 && (visibleTranscriptIndex ?? oldCount) >= oldCount - 2 {
                                withAnimation {
                                    proxy.scrollTo(newCount - 1, anchor: .bottom)
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.hkWarmCanvas.ignoresSafeArea())
            } secondary: { isSplit in
                if isSplit {
                    liveControlDeck(sid: sid)
                } else {
                    VStack(spacing: 0) {
                        // Coordinator Error
                        if let errorMsg = coordinator.errorMessage(for: sid) {
                            HStack(spacing: 6) {
                                Image(systemName: "exclamationmark.circle.fill")
                                    .foregroundStyle(.red)
                                Text(errorMsg)
                                    .font(.footnote)
                                    .foregroundStyle(.red)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 6)
                        }

                        // Bottom Action Bar
                        liveActionBar(sid: sid)
                    }
                }
            }
            .background(Color.hkWarmCanvas.ignoresSafeArea())
            .navigationTitle(String(localized: "Live Call"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                #if DEBUG
                if AppStoreScreenshotFixtures.isNativeUIReview,
                   AppStoreScreenshotFixtures.scenario == .longTranscript {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Append fixture line") {
                            AppStoreScreenshotFixtures.appendReviewTranscript(appState)
                        }
                        .accessibilityIdentifier("fixture.appendTranscript")
                        .accessibilityValue(String(appState.transcriptLines.count))
                    }
                }
                #endif
                if let onDone {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(String(localized: "Done")) {
                            onDone()
                        }
                        .font(.headline)
                        .accessibilityIdentifier("call.liveDone")
                    }
                }
            }
        } else {
            ContentUnavailableView(
                String(localized: "Call details unavailable"),
                systemImage: "phone.badge.questionmark",
                description: Text(String(localized: "This call is no longer active."))
            )
            .toolbar {
                if let onDone {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(String(localized: "Done")) {
                            onDone()
                        }
                        .font(.headline)
                        .accessibilityIdentifier("call.liveDone")
                    }
                }
            }
        }
    }

    private func liveHeaderStrip(sid: String) -> some View {
        let isAX = dynamicTypeSize.isAccessibilitySize
        let headerLayout = isAX ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))

        return headerLayout {
            HStack(spacing: 12) {
                HKAvatar(name: appState.activeCallerName, phone: appState.activeCallerPhone, size: 44)

                VStack(alignment: .leading, spacing: 2) {
                    Text(callerDisplayName)
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(callerSubtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if !isAX {
                Spacer()
            }

            VStack(alignment: isAX ? .leading : .trailing, spacing: 3) {
                HStack(spacing: 6) {
                    if appState.callIgnored || coordinator.isTakingMessage(for: sid) {
                        HKStatusDot(color: .hkOrange, size: 7)
                        Text(String(localized: "Taking message"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.hkOrange)
                    } else if coordinator.isDeclinePending(for: sid) {
                        ProgressView()
                            .scaleEffect(0.6)
                        Text(String(localized: "Requesting…"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.hkOrange)
                    } else if coordinator.isAcceptPending(for: sid) {
                        ProgressView()
                            .scaleEffect(0.6)
                        Text(String(localized: "Connecting…"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.hkGreen)
                    } else {
                        HKPulseDot(color: .hkGreen, size: 6)
                        Text(String(localized: "Screening"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.hkGreen)
                    }
                }

                TimelineView(.periodic(from: .now, by: 1.0)) { _ in
                    Text(formattedElapsed)
                        .font(.caption.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color.white.ignoresSafeArea(edges: .horizontal))
        .overlay(alignment: .bottom) {
            Divider()
        }
    }

    /// Compact tactile control deck presented on the secondary pane when iPhone Duo is
    /// unfolded or propped in tabletop posture—avoids repeating caller identity already
    /// visible in the live header strip while keeping primary actions prominent.
    private func liveControlDeck(sid: String) -> some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                HKPulseDot(color: .hkGreen, size: 7)
                Text(appState.callIgnored || coordinator.isTakingMessage(for: sid)
                     ? String(localized: "Kevin is taking a message")
                     : String(localized: "Ready to take over live"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.hkInk)
                Spacer()
            }
            .padding(.horizontal, 4)

            if let errorMsg = coordinator.errorMessage(for: sid) {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.circle.fill")
                        .foregroundStyle(.red)
                    Text(errorMsg)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.hkAmberTint, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            if coordinator.canCheckStatus(for: sid) {
                Button(String(localized: "Check status")) {
                    Task {
                        #if DEBUG
                        if AppStoreScreenshotFixtures.isEnabled { return }
                        #endif
                        let auth = appState.currentAuthContext()
                        let scope = appState.callLifecycleSnapshot
                        guard lease.isValid(auth: auth, scope: scope) else { return }
                        _ = await coordinator.checkStatus(callSid: sid)
                    }
                }
                .buttonStyle(HKSecondaryButtonStyle())
                .disabled(AppStoreScreenshotFixtures.isEnabled)
                .accessibilityIdentifier("call.liveCheckStatus")
            }

            if appState.callIgnored || coordinator.isTakingMessage(for: sid) {
                Button {
                    let auth = appState.currentAuthContext()
                    let scope = appState.callLifecycleSnapshot
                    if lease.isValid(auth: auth, scope: scope) {
                        appState.clearActiveCall()
                        StoreReviewManager.shared.incrementScreenedCallCount()
                        StoreReviewManager.shared.requestReviewIfEligible()
                        onDone?()
                    }
                } label: {
                    Text(String(localized: "Dismiss Call"))
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(.bordered)
                .tint(.primary)
                .accessibilityIdentifier("call.liveDismiss")
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        pickupButton(sid: sid)
                        takeMessageButton(sid: sid)
                    }

                    VStack(spacing: 10) {
                        pickupButton(sid: sid)
                        takeMessageButton(sid: sid)
                    }
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .background(Color.white.ignoresSafeArea(edges: .horizontal))
        .overlay(alignment: .top) {
            Divider()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("call.liveControlDeck")
    }

    private func liveActionBar(sid: String) -> some View {
        VStack(spacing: 10) {
            if coordinator.canCheckStatus(for: sid) {
                Button(String(localized: "Check status")) {
                    Task {
                        #if DEBUG
                        if AppStoreScreenshotFixtures.isEnabled { return }
                        #endif
                        let auth = appState.currentAuthContext()
                        let scope = appState.callLifecycleSnapshot
                        guard lease.isValid(auth: auth, scope: scope) else { return }
                        _ = await coordinator.checkStatus(callSid: sid)
                    }
                }
                .buttonStyle(HKSecondaryButtonStyle())
                .disabled(AppStoreScreenshotFixtures.isEnabled)
                .accessibilityIdentifier("call.liveCheckStatus")
            }

            if appState.callIgnored || coordinator.isTakingMessage(for: sid) {
                Button {
                    let auth = appState.currentAuthContext()
                    let scope = appState.callLifecycleSnapshot
                    if lease.isValid(auth: auth, scope: scope) {
                        appState.clearActiveCall()
                        StoreReviewManager.shared.incrementScreenedCallCount()
                        StoreReviewManager.shared.requestReviewIfEligible()
                        onDone?()
                    }
                } label: {
                    Text(String(localized: "Dismiss Call"))
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 46)
                }
                .buttonStyle(.bordered)
                .tint(.primary)
                .accessibilityIdentifier("call.liveDismiss")
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        pickupButton(sid: sid)
                        takeMessageButton(sid: sid)
                    }

                    VStack(spacing: 10) {
                        pickupButton(sid: sid)
                        takeMessageButton(sid: sid)
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 16)
        .background(Color.white)
        .overlay(alignment: .top) {
            Divider()
        }
    }

    private func pickupButton(sid: String) -> some View {
        Button {
            Task {
                #if DEBUG
                if AppStoreScreenshotFixtures.isEnabled { return }
                #endif
                let auth = appState.currentAuthContext()
                let scope = appState.callLifecycleSnapshot
                guard lease.isValid(auth: auth, scope: scope) else { return }
                _ = await coordinator.pickUp(callSid: sid, authContext: lease.auth)
            }
        } label: {
            HStack(spacing: 6) {
                if coordinator.isAcceptPending(for: sid) {
                    ProgressView()
                        .tint(.white)
                } else {
                    Image(systemName: "phone.fill")
                        .font(.system(size: 16, weight: .semibold))
                }
                Text(String(localized: "Pick up"))
                    .font(.subheadline.weight(.semibold))
                    .multilineTextAlignment(.center)
            }
        }
        .buttonStyle(CallActionPrimaryButtonStyle())
        .disabled(AppStoreScreenshotFixtures.isEnabled || coordinator.isActionPending(for: sid))
        .accessibilityIdentifier("call.livePickup")
    }

    private func takeMessageButton(sid: String) -> some View {
        Button {
            Task {
                #if DEBUG
                if AppStoreScreenshotFixtures.isEnabled { return }
                #endif
                let auth = appState.currentAuthContext()
                let scope = appState.callLifecycleSnapshot
                guard lease.isValid(auth: auth, scope: scope) else { return }
                _ = await coordinator.takeMessage(callSid: sid, authContext: lease.auth)
            }
        } label: {
            HStack(spacing: 6) {
                if coordinator.isDeclinePending(for: sid) {
                    ProgressView()
                        .tint(Color.hkInk)
                        .scaleEffect(0.8)
                } else {
                    Image(systemName: "text.bubble.fill")
                        .font(.system(size: 16, weight: .semibold))
                }
                Text(String(localized: "Take a message"))
                    .font(.subheadline.weight(.semibold))
                    .multilineTextAlignment(.center)
            }
        }
        .buttonStyle(CallActionSecondaryButtonStyle())
        .disabled(AppStoreScreenshotFixtures.isEnabled || coordinator.isActionPending(for: sid))
        .accessibilityIdentifier("call.liveMessage")
    }

    private var callerDisplayName: String {
        let name = appState.activeCallerName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty { return name }
        let phone = appState.activeCallerPhone.trimmingCharacters(in: .whitespacesAndNewlines)
        return phone.isEmpty ? String(localized: "Unknown Caller") : PhoneFormatter.format(phone)
    }

    private var callerSubtitle: String {
        let reason = appState.activeCallReason.trimmingCharacters(in: .whitespacesAndNewlines)
        if !reason.isEmpty {
            return reason
        }
        if appState.transcriptLines.contains(where: { $0.text.hasPrefix("Caller:") }) {
            return String(localized: "Details captured — ready to pick up")
        }
        return String(localized: "Finding out why they’re calling…")
    }

    private var formattedElapsed: String {
        #if DEBUG
        if AppStoreScreenshotFixtures.isEnabled {
            return "2:17"
        }
        #endif
        guard let start = appState.callStartTime else { return "0:00" }
        let elapsed = max(0, Date().timeIntervalSince(start))
        let minutes = Int(elapsed) / 60
        let seconds = Int(elapsed) % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
}

/// A single transcript chat bubble.
private struct TranscriptBubble: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    let text: String

    private var isKevin: Bool {
        text.hasPrefix("Kevin:")
    }

    private var speakerName: String {
        if text.hasPrefix("Kevin:") { return "Kevin" }
        if text.hasPrefix("Caller:") { return "Caller" }
        return ""
    }

    private var bodyText: String {
        if let range = text.range(of: ": ") {
            return String(text[range.upperBound...])
        }
        return text
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if isKevin {
                Spacer(minLength: 32)
            }

            VStack(alignment: isKevin ? .trailing : .leading, spacing: 4) {
                if !speakerName.isEmpty {
                    Text(speakerName)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }

                Text(bodyText)
                    .font(.body)
                    .foregroundStyle(isKevin ? .white : Color.hkInk)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(
                        isKevin
                            ? Color(red: 0.098, green: 0.090, blue: 0.086)
                            : Color.white,
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                    )
                    .overlay {
                        if !isKevin {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(Color.black.opacity(0.08), lineWidth: 1)
                        }
                    }
            }
            .frame(
                maxWidth: DuoLayoutPolicy.transcriptBubbleMaxWidth(horizontalSizeClass: horizontalSizeClass),
                alignment: isKevin ? .trailing : .leading
            )

            if !isKevin {
                Spacer(minLength: 32)
            }
        }
        .frame(maxWidth: .infinity, alignment: isKevin ? .trailing : .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Call Action Button Styles

private struct CallActionPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(Color.hkForest.opacity(configuration.isPressed ? 0.85 : 1.0))
            .clipShape(RoundedRectangle(cornerRadius: HKRadius.button, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

private struct CallActionSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        let foregroundColor: Color = .hkInk
        let fillColor: Color = Color.hkInk.opacity(configuration.isPressed ? 0.10 : 0.05)
        let strokeColor: Color = Color.hkInk.opacity(0.15)

        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(foregroundColor)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(
                RoundedRectangle(cornerRadius: HKRadius.button, style: .continuous)
                    .fill(fillColor)
            )
            .overlay(
                RoundedRectangle(cornerRadius: HKRadius.button, style: .continuous)
                    .stroke(strokeColor, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: HKRadius.button, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
