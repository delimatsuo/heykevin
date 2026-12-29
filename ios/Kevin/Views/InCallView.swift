import SwiftUI

struct InCallView: View {
    let lease: CallPresentationLease
    @EnvironmentObject var appState: AppState
    @ObservedObject var callManager = CallManager.shared
    @State private var elapsed: TimeInterval = 0
    @State private var timer: Timer?
    @State private var visibleTranscriptIndex: Int?

    var body: some View {
        let auth = appState.currentAuthContext()
        let scope = appState.callLifecycleSnapshot

        ZStack {
            // Unified warm canvas across both panes (no harsh cream-vs-white split seam)
            Color.hkWarmCanvas
                .ignoresSafeArea()

            if lease.isValid(auth: auth, scope: scope) {
                let snapshot = appState.screeningTranscript(for: lease)
                let lines = snapshot?.lines ?? []

                DuoSplitContainer(horizontalRatio: 0.54, verticalRatio: 0.58) { isSplit in
                    VStack(spacing: 0) {
                        // Compact Caller Header
                        compactHeader(showsConnectedBadge: !isSplit)
                            .padding(.top, 14)
                            .padding(.horizontal, 18)
                            .padding(.bottom, 12)
                            .background(Color.white.ignoresSafeArea(edges: .top))

                        Divider()
                            .background(Color.hkDivider)

                        // Frozen Screening Transcript Area (occupies available space)
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text(String(localized: "Before you joined"))
                                    .font(.caption.weight(.semibold))
                                    .textCase(.uppercase)
                                    .tracking(0.6)
                                    .foregroundStyle(Color.hkInkSecondary)
                                    .accessibilityIdentifier("incall.section.beforeJoined")
                                Spacer()
                            }
                            .padding(.horizontal, 18)
                            .padding(.top, 12)

                            if lines.isEmpty {
                                VStack(spacing: 8) {
                                    Spacer()
                                    Text(String(localized: "No screening transcript was captured before you joined."))
                                        .font(.subheadline)
                                        .foregroundStyle(Color.hkInkSecondary)
                                        .multilineTextAlignment(.center)
                                        .padding(.horizontal, 24)
                                        .accessibilityIdentifier("incall.emptyTranscript")
                                    Spacer()
                                }
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                            } else {
                                ScrollViewReader { proxy in
                                    ScrollView {
                                        VStack(spacing: 10) {
                                            ForEach(Array(lines.enumerated()), id: \.offset) { idx, line in
                                                InCallFrozenTranscriptBubble(text: line)
                                                    .id(idx)
                                            }
                                        }
                                        .scrollTargetLayout()
                                        .padding(.horizontal, 18)
                                        .padding(.top, 6)
                                        .padding(.bottom, 22)
                                    }
                                    .scrollPosition(id: $visibleTranscriptIndex, anchor: .top)
                                    .onAppear {
                                        if let saved = visibleTranscriptIndex, saved < lines.count {
                                            proxy.scrollTo(saved, anchor: .top)
                                        }
                                    }
                                    .overlay(alignment: .bottom) {
                                        LinearGradient(
                                            colors: [Color.hkWarmCanvas.opacity(0), Color.hkWarmCanvas],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        )
                                        .frame(height: 28)
                                        .allowsHitTesting(false)
                                    }
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } secondary: { isSplit in
                    if isSplit {
                        splitCallControlDeck
                    } else {
                        VStack(spacing: 0) {
                            Divider()
                                .background(Color.hkDivider)

                            // Persistent Call Controls (Outside scroll)
                            callControls
                                .padding(.top, 16)
                                .padding(.bottom, 28)
                                .frame(maxWidth: .infinity)
                                .background(Color.white.ignoresSafeArea(edges: .bottom))
                        }
                    }
                }
            } else {
                VStack {
                    Spacer()
                    Text(String(localized: "Call is no longer active."))
                        .font(.headline)
                        .foregroundStyle(Color.hkInkSecondary)
                    Spacer()
                }
            }
        }
        .onAppear { startTimer() }
        .onDisappear { stopTimer() }
        .onChange(of: callManager.callStartTime) {
            startTimer()
        }
    }

    // MARK: - Compact Header

    private func compactHeader(showsConnectedBadge: Bool) -> some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(Color.hkSurface)
                    .frame(width: 44, height: 44)

                if !callerInitials.isEmpty {
                    Text(callerInitials)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Color.hkInk)
                } else {
                    Image(systemName: "person.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(Color.hkInk)
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(displayName)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(Color.hkInk)
                    .lineLimit(1)

                if !callManager.callerName.isEmpty && !callManager.callerPhone.isEmpty {
                    Text(PhoneFormatter.format(callManager.callerPhone))
                        .font(.caption)
                        .foregroundStyle(Color.hkInkSecondary)
                        .monospacedDigit()
                }
                if let reason = appState.screeningTranscript(for: lease)?.reason, !reason.isEmpty {
                    Text(reason)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Color.hkForest)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            if showsConnectedBadge {
                HStack(spacing: 5) {
                    HKPulseDot(color: .hkGreen, size: 6)
                    Text(String(localized: "Connected"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.hkGreen)
                    Text(formattedElapsed)
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(Color.hkInk)
                        .accessibilityIdentifier("incall.duration")
                }
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.hkGreen.opacity(0.10), in: Capsule())
            } else {
                Text(formattedElapsed)
                    .font(.subheadline.monospacedDigit().weight(.medium))
                    .foregroundStyle(Color.hkInkSecondary)
                    .accessibilityIdentifier("incall.duration")
            }
        }
    }

    // MARK: - Call Controls

    /// Dedicated hands-free cockpit shown on the lower/right panel when
    /// iPhone Duo is propped in tabletop posture or unfolded wide.
    private var splitCallControlDeck: some View {
        let reason = appState.screeningTranscript(for: lease)?.reason ?? ""

        return GeometryReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 18) {
                    // Caller & Live Connection Brief Card
                    VStack(spacing: 12) {
                        HStack(spacing: 8) {
                            HKPulseDot(color: .hkGreen, size: 7)
                            Text(String(localized: "Connected"))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.hkGreen)
                            Text("•")
                                .foregroundStyle(Color.hkInkMuted)
                            Text(formattedElapsed)
                                .font(.subheadline.monospacedDigit().weight(.semibold))
                                .foregroundStyle(Color.hkInk)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(Color.hkGreen.opacity(0.10), in: Capsule())

                        VStack(spacing: 4) {
                            Text(displayName)
                                .font(.title2.weight(.bold))
                                .foregroundStyle(Color.hkInk)
                                .multilineTextAlignment(.center)

                            if !callManager.callerPhone.isEmpty {
                                Text(PhoneFormatter.format(callManager.callerPhone))
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(Color.hkInkSecondary)
                                    .monospacedDigit()
                            }
                        }

                        if !reason.isEmpty {
                            Label(reason, systemImage: "sparkles")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(Color.hkForest)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(Color.hkWarmCanvas, in: Capsule())
                                .overlay(Capsule().stroke(Color.hkDivider, lineWidth: 1))
                        }

                        Text(String(localized: "You're live with the caller. Kevin's screening transcript stays visible on the left."))
                            .font(.caption)
                            .foregroundStyle(Color.hkInkSecondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(20)
                    .frame(maxWidth: 380)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .stroke(Color.hkDivider, lineWidth: 1)
                    )
                    .shadow(color: Color.black.opacity(0.03), radius: 10, x: 0, y: 3)

                    // Elevated Call Control Pad
                    callControls
                        .padding(.horizontal, 24)
                        .padding(.vertical, 22)
                        .frame(maxWidth: 380)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .stroke(Color.hkDivider, lineWidth: 1)
                        )
                        .shadow(color: Color.black.opacity(0.03), radius: 10, x: 0, y: 3)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 20)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height, alignment: .center)
            }
        }
        .background(Color.hkWarmCanvas.ignoresSafeArea())
        .overlay(alignment: .leading) {
            Divider()
                .background(Color.hkDivider)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("incall.controlDeck")
    }

    private var callControls: some View {
        VStack(spacing: 20) {
            HStack(spacing: 48) {
                // Mute
                CallControlButton(
                    icon: callManager.isMuted ? "mic.slash.fill" : "mic.fill",
                    label: String(localized: "Mute"),
                    isActive: callManager.isMuted
                ) {
                    callManager.toggleMute()
                }
                .accessibilityIdentifier("incall.mute")

                // Speaker
                CallControlButton(
                    icon: callManager.isSpeaker ? "speaker.wave.3.fill" : "speaker.fill",
                    label: String(localized: "Speaker"),
                    isActive: callManager.isSpeaker
                ) {
                    callManager.toggleSpeaker()
                }
                .accessibilityIdentifier("incall.speaker")
            }

            // End call button
            VStack(spacing: 6) {
                Button {
                    callManager.endCall()
                } label: {
                    ZStack {
                        Circle()
                            .fill(.red)
                            .frame(width: 68, height: 68)

                        Image(systemName: "phone.down.fill")
                            .font(.system(size: 26))
                            .foregroundStyle(.white)
                    }
                }
                .accessibilityIdentifier("incall.end")

                Text(String(localized: "End"))
                    .font(.caption)
                    .foregroundStyle(Color.hkInkSecondary)
            }
        }
    }

    // MARK: - Helpers

    private var displayName: String {
        if !callManager.callerName.isEmpty {
            return callManager.callerName
        }
        if !callManager.callerPhone.isEmpty {
            return PhoneFormatter.format(callManager.callerPhone)
        }
        return String(localized: "Unknown")
    }

    private var callerInitials: String {
        let name = callManager.callerName
        guard !name.isEmpty else { return "" }
        let parts = name.split(separator: " ")
        if parts.count >= 2 {
            return "\(parts[0].prefix(1))\(parts[1].prefix(1))".uppercased()
        }
        return String(name.prefix(2)).uppercased()
    }

    private var formattedElapsed: String {
        let total = Int(elapsed)
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%d:%02d", minutes, seconds)
    }

    private func startTimer() {
        stopTimer()
        #if DEBUG
        if AppStoreScreenshotFixtures.isNativeUIReview {
            elapsed = 137
            return
        }
        #endif
        if let start = callManager.callStartTime {
            elapsed = Date().timeIntervalSince(start)
        }
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            if let start = callManager.callStartTime {
                elapsed = Date().timeIntervalSince(start)
            }
        }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }
}

// MARK: - Call Control Button

struct CallControlButton: View {
    let icon: String
    let label: String
    var isActive: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(isActive ? Color.hkCobalt : Color.hkSurface)
                        .frame(width: 60, height: 60)

                    Image(systemName: icon)
                        .font(.system(size: 24))
                        .foregroundStyle(isActive ? Color.white : Color.hkInk)
                }

                Text(label)
                    .font(.caption)
                    .foregroundStyle(Color.hkInkSecondary)
            }
        }
    }
}

private struct InCallFrozenTranscriptBubble: View {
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
                Spacer(minLength: 28)
            }

            VStack(alignment: isKevin ? .trailing : .leading, spacing: 3) {
                if !speakerName.isEmpty {
                    Text(speakerName)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }

                Text(bodyText)
                    .font(.subheadline)
                    .foregroundStyle(isKevin ? .white : Color.hkInk)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(
                        isKevin
                            ? Color(red: 0.098, green: 0.090, blue: 0.086)
                            : Color.white,
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                    )
                    .overlay {
                        if !isKevin {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(Color.black.opacity(0.08), lineWidth: 1)
                        }
                    }
            }
            .frame(
                maxWidth: DuoLayoutPolicy.transcriptBubbleMaxWidth(
                    horizontalSizeClass: horizontalSizeClass,
                    compactMaxWidth: DuoLayoutPolicy.compactInCallBubbleMaxWidth
                ),
                alignment: isKevin ? .trailing : .leading
            )

            if !isKevin {
                Spacer(minLength: 28)
            }
        }
        .frame(maxWidth: .infinity, alignment: isKevin ? .trailing : .leading)
    }
}
