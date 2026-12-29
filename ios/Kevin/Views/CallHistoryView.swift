import SwiftUI

/// Main native screened call journal view.
/// Integrates bounded pagination, date grouping, live active call cards,
/// search and filtering before pagination, and single-owner navigation.
struct CallHistoryView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @EnvironmentObject var appState: AppState
    @ObservedObject var historyModel: CallHistoryModel
    @ObservedObject var navigation: FrontendNavigation
    var selectedCallId: String? = nil
    var isSplitSidebar: Bool = false
    var isLiveCallShownInSplitDetail: Bool = false
    var onOpenSettings: (() -> Void)? = nil
    @State private var isSwitchingBannerMode = false

    init(
        historyModel: CallHistoryModel,
        navigation: FrontendNavigation,
        selectedCallId: String? = nil,
        isSplitSidebar: Bool = false,
        isLiveCallShownInSplitDetail: Bool = false,
        onOpenSettings: (() -> Void)? = nil
    ) {
        self.historyModel = historyModel
        self.navigation = navigation
        self.selectedCallId = selectedCallId
        self.isSplitSidebar = isSplitSidebar
        self.isLiveCallShownInSplitDetail = isLiveCallShownInSplitDetail
        self.onOpenSettings = onOpenSettings
    }

    private var rowHorizontalInset: CGFloat {
        isSplitSidebar ? 12 : 16
    }

    var body: some View {
        NavigationStack {
            callHistoryList
        }
    }

    private var callHistoryList: some View {
        List {
                // Top active call card: compact live indicator row when unfolded split detail
                // already displays full live transcript & controls, full card on compact screens.
                if let lease = appState.ownedActiveCallLease {
                    Section {
                        if isLiveCallShownInSplitDetail {
                            CompactSplitLiveCallRow(lease: lease, onOpenLive: { validLease in
                                navigation.openLive(lease: validLease)
                            })
                        } else {
                            ActiveCallCard(lease: lease, onOpenLive: { validLease in
                                navigation.openLive(lease: validLease)
                            })
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 6, leading: rowHorizontalInset, bottom: 6, trailing: rowHorizontalInset))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }

                // Search, Filter, and Count Header Section
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        activeProfileBanner
                        searchBar
                        filterPicker
                        tagFilterRow
                        if !historyModel.showingCountLabel.isEmpty {
                            Text(historyModel.showingCountLabel)
                                .font(.caption)
                                .foregroundStyle(Color.hkInkMuted)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .accessibilityIdentifier("calls.count")
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 4, leading: rowHorizontalInset, bottom: 4, trailing: rowHorizontalInset))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }

                // Retained error banner on reload failure while existing calls stay visible
                if let retainedError = historyModel.retainedErrorMessage {
                    Section {
                        retainedErrorBanner(message: retainedError)
                            .listRowInsets(EdgeInsets(top: 4, leading: rowHorizontalInset, bottom: 4, trailing: rowHorizontalInset))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    }
                }

                if historyModel.needsAccountRecovery {
                    Section {
                        VStack(spacing: 12) {
                            Text(String(localized: "Sign in to reconnect your account and view call history."))
                                .multilineTextAlignment(.center)
                            Button(String(localized: "Sign In Again")) { appState.beginAccountRecovery() }
                                .buttonStyle(.borderedProminent)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 20)
                        .accessibilityIdentifier("calls.reconnect")
                    }
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }

                // Initial load error state when no calls are cached
                if let errorMessage = historyModel.errorMessage, !historyModel.hasCalls {
                    Section {
                        initialErrorView(message: errorMessage)
                            .listRowInsets(EdgeInsets(top: 24, leading: rowHorizontalInset, bottom: 24, trailing: rowHorizontalInset))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    }
                }

                // Empty state
                if let emptyState = historyModel.emptyState {
                    Section {
                        emptyStateView(emptyState)
                            .listRowInsets(EdgeInsets(top: 32, leading: rowHorizontalInset, bottom: 32, trailing: rowHorizontalInset))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    }
                }

                // Grouped call rows
                if !historyModel.groupedVisibleCalls.isEmpty {
                    ForEach(historyModel.groupedVisibleCalls) { group in
                        Section(
                            header: Text(group.title.uppercased())
                                .font(.system(size: 11, weight: .bold))
                                .tracking(0.6)
                                .foregroundStyle(Color.hkInkMuted)
                                .padding(.leading, rowHorizontalInset)
                        ) {
                            ForEach(group.calls) { call in
                                Button(action: navigation.makeHistoricalSelectionAction(call: call, expectedAuth: historyModel.activeAuthContext)) {
                                    CallRow(
                                        call: call,
                                        isUnread: historyModel.isCallUnread(call),
                                        isSelected: selectedCallId == call.id
                                    )
                                }
                                .buttonStyle(.plain)
                                .listRowInsets(EdgeInsets(top: 5, leading: rowHorizontalInset, bottom: 5, trailing: rowHorizontalInset))
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                                .accessibilityIdentifier("calls.row.\(call.id)")
                            }
                        }
                    }

                    // Bounded pagination footer
                    Section {
                        paginationFooter
                            .listRowInsets(EdgeInsets(top: 12, leading: rowHorizontalInset, bottom: 28, trailing: rowHorizontalInset))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Color.hkWarmCanvas.ignoresSafeArea())
            .preferredColorScheme(.light)
            .navigationTitle(String(localized: "Calls"))
            .navigationBarTitleDisplayMode(isSplitSidebar ? .inline : .large)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(
                        action: historyModel.makeMarkAllReadAction(expectedAuth: historyModel.activeAuthContext)
                    ) {
                        Label(String(localized: "Mark All Read"), systemImage: "checkmark.circle")
                    }
                    .tint(historyModel.unreadCount > 0 ? Color.hkInk : Color.hkInkMuted)
                    .disabled(historyModel.unreadCount == 0)
                    .accessibilityIdentifier("calls.markAllRead")
                    .accessibilityLabel(String(localized: "Mark All Read"))
                    .accessibilityHint(String(localized: "Marks all calls in this history as read, including hidden pages."))
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        onOpenSettings?()
                    } label: {
                        Label(String(localized: "Settings"), systemImage: "person.crop.circle")
                    }
                    .tint(Color.hkInk)
                    .accessibilityIdentifier("nav.settings")
                    .accessibilityLabel(String(localized: "Settings"))
                }
            }
            .refreshable {
                await historyModel.loadCalls()
            }
            .onAppear {
                #if DEBUG
                if AppStoreScreenshotFixtures.isEnabled { return }
                #endif
                StoreReviewManager.shared.requestReviewIfEligible()
            }
    }

    // MARK: - Subviews

    private var activeProfileBanner: some View {
        let isBusiness = !appState.isPersonalMode
        let titleText = isBusiness
            ? (appState.businessName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? String(localized: "Business Receptionist")
                : appState.businessName)
            : (appState.userName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? String(localized: "Personal Assistant")
                : String(localized: "\(appState.userName)'s Assistant"))
        let subtitleText = isBusiness
            ? String(localized: "Business intake & pricing")
            : String(localized: "Screening unknown callers")

        return HStack(alignment: .center, spacing: 10) {
            Button {
                navigation.selectedTab = .kevin
            } label: {
                HStack(alignment: .center, spacing: 10) {
                    Image(systemName: isBusiness ? "briefcase.fill" : "shield.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.hkForest)
                        .frame(width: 36, height: 36)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.hkGreen.opacity(0.12))
                        )

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(Color.hkGreen)
                                .frame(width: 6, height: 6)
                            Text(isBusiness
                                 ? String(localized: "BUSINESS ACTIVE")
                                 : String(localized: "PERSONAL ACTIVE"))
                                .font(.system(size: 10, weight: .bold))
                                .tracking(0.5)
                                .foregroundStyle(Color.hkGreen)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                        Text(titleText)
                            .font(.system(size: 14.5, weight: .bold))
                            .foregroundStyle(Color.hkInk)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Text(subtitleText)
                            .font(.system(size: 12))
                            .foregroundStyle(Color.hkInkSecondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                Task { await switchProfileFromBanner() }
            } label: {
                if isSwitchingBannerMode {
                    ProgressView()
                        .scaleEffect(0.75)
                        .frame(width: 52, height: 28)
                } else {
                    Text(String(localized: "Switch"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.hkInk)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(Color.hkSurface)
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(Color.hkDivider, lineWidth: 1)
                        )
                }
            }
            .buttonStyle(.borderless)
            .disabled(isSwitchingBannerMode)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white)
                .shadow(color: Color.black.opacity(0.03), radius: 6, x: 0, y: 2)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.hkDivider, lineWidth: 1)
        )
        .accessibilityIdentifier("calls.activeProfileBanner")
    }

    private func switchProfileFromBanner() async {
        let auth = appState.currentAuthContext()
        guard auth.isValid, !isSwitchingBannerMode else {
            navigation.selectedTab = .kevin
            return
        }
        let targetMode = appState.isPersonalMode ? "business" : "personal"
        isSwitchingBannerMode = true
        defer { isSwitchingBannerMode = false }

        #if DEBUG
        if AppStoreScreenshotFixtures.isEnabled {
            appState.mode = targetMode
            return
        }
        #endif

        switch await APIClient.shared.updateContractorMode(contractorId: auth.contractorId, mode: targetMode) {
        case .success:
            appState.mode = targetMode
        case .entitlementRequired, .failed:
            navigation.selectedTab = .kevin
        }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Color.hkInkSecondary)
                .font(.subheadline)

            TextField(
                String(localized: "Search calls, names, or transcripts"),
                text: Binding(
                    get: { historyModel.searchQuery },
                    set: { historyModel.setSearchQuery($0) }
                )
            )
            .font(.system(size: 15))
            .foregroundStyle(Color.hkInk)
            .textFieldStyle(.plain)
            .accessibilityIdentifier("calls.search")

            if !historyModel.searchQuery.isEmpty {
                Button {
                    historyModel.clearSearch()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Color.hkInkSecondary)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "Clear search"))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.white, in: Capsule())
        .overlay(
            Capsule()
                .stroke(Color.hkDivider, lineWidth: 1)
        )
    }

    @ViewBuilder
    private var tagFilterRow: some View {
        if !historyModel.availableTags.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(historyModel.availableTags) { tag in
                        let isSelected = historyModel.selectedTag == tag
                        Button {
                            historyModel.setTagFilter(isSelected ? nil : tag)
                        } label: {
                            CallTagChip(tag: tag, isSelected: isSelected, isFilter: true)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
            }
        }
    }

    private var filterPicker: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 6))
            : AnyLayout(HStackLayout(spacing: 4))

        return layout {
            ForEach(CallHistoryFilter.allCases.filter { $0 != .spam }) { filter in
                let isSelected = historyModel.selectedFilter == filter
                Button {
                    historyModel.setFilter(filter)
                } label: {
                    Text(filter.localizedTitle)
                        .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .background(
                            isSelected ? Color.white : Color.clear,
                            in: Capsule()
                        )
                        .foregroundStyle(isSelected ? Color.hkInk : Color.hkInkSecondary)
                        .shadow(color: isSelected ? Color.black.opacity(0.06) : .clear, radius: 3, x: 0, y: 1)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Color.hkSurface, in: Capsule())
        .overlay(
            Capsule()
                .stroke(Color.hkDivider, lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("calls.filter")
    }

    private func retainedErrorBanner(message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.hkOrange)
                .font(.subheadline)
            Text(message)
                .font(.footnote)
                .foregroundStyle(Color.hkInk)
                .lineLimit(2)
            Spacer()
            Button(String(localized: "Retry")) {
                Task { await historyModel.loadCalls() }
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Color.hkInk)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .padding(12)
        .background(Color.hkAmberTint, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func initialErrorView(message: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 36))
                .foregroundStyle(Color.hkInkSecondary)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(Color.hkInkSecondary)
                .multilineTextAlignment(.center)
            Button(String(localized: "Retry")) {
                Task { await historyModel.loadCalls() }
            }
            .buttonStyle(HKDarkPrimaryButtonStyle())
            .frame(minHeight: 44)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
    }

    private func emptyStateView(_ state: CallHistoryEmptyState) -> some View {
        VStack(spacing: 12) {
            Image(systemName: stateIcon(for: state))
                .font(.system(size: 40))
                .foregroundStyle(Color.hkInkSecondary.opacity(0.6))

            Text(state.title)
                .font(.headline)
                .foregroundStyle(Color.hkInk)

            Text(state.description)
                .font(.subheadline)
                .foregroundStyle(Color.hkInkSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)

            if state == .noMatches {
                Button(String(localized: "Clear search")) {
                    historyModel.clearSearch()
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.hkInk)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .padding(.top, 4)
            } else if state == .noUnread || state == .noSpam {
                Button(String(localized: "Show all")) {
                    historyModel.setFilter(.all)
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.hkInk)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.hkDivider, lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
    }

    private func stateIcon(for state: CallHistoryEmptyState) -> String {
        switch state {
        case .noCalls:   return "phone.badge.waveform"
        case .noUnread:  return "tray"
        case .noSpam:    return "hand.raised.slash"
        case .noMatches: return "magnifyingglass"
        }
    }

    private var paginationFooter: some View {
        VStack(spacing: 10) {
            if historyModel.canShowMore {
                Button {
                    historyModel.showMore()
                } label: {
                    Text(String(localized: "Show 20 more"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.hkInk)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Color.hkSurface, in: Capsule())
                        .overlay(Capsule().stroke(Color.hkDivider, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("calls.showMore")
            }

            Text(historyModel.historyFootnoteLabel)
                .font(.caption2)
                .foregroundStyle(Color.hkInkMuted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
    }
}

// MARK: - Call Row

struct CallTagChip: View {
    let tag: CallTag
    var isSelected: Bool = false
    /// Filter chips sit on the page background, which is the same colour as a call row's chip fill.
    var isFilter: Bool = false

    private var foreground: Color {
        if isSelected { return .white }
        return tag.isUrgent ? Color.hkRed : Color.hkInkSecondary
    }

    private var fill: Color {
        if isSelected { return .hkInk }
        if tag.isUrgent { return Color.hkRed.opacity(0.11) }
        return isFilter ? .hkSurface : .hkWarmCanvas
    }

    var body: some View {
        HStack(spacing: 4) {
            if tag.isUrgent && !isSelected {
                Image(systemName: "exclamationmark.circle.fill")
                    .font(.system(size: 10, weight: .bold))
            }
            Text(tag.localizedTitle)
                .font(.system(size: 11, weight: .semibold))
                .lineLimit(1)
        }
        .fixedSize(horizontal: true, vertical: false)
        .padding(.horizontal, isFilter ? 11 : 9)
        .padding(.vertical, isFilter ? 7 : 4)
        .background(fill, in: Capsule())
        .overlay {
            if isFilter && !isSelected {
                Capsule().strokeBorder(tag.isUrgent ? Color.hkRed.opacity(0.28) : Color.hkDivider, lineWidth: 1)
            }
        }
        .foregroundStyle(foreground)
    }
}

struct CallRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let call: CallRecord
    var isUnread: Bool = false
    var isSelected: Bool = false

    private var isAccessibilitySize: Bool {
        dynamicTypeSize.isAccessibilitySize
    }

    private var turnCount: Int {
        call.transcript
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                HKAvatar(name: call.callerName, phone: call.callerPhone, size: 42)

                VStack(alignment: .leading, spacing: 3) {
                    Text(call.displayName)
                        .font(.system(size: 15.5, weight: isUnread ? .bold : .semibold))
                        .foregroundStyle(call.isSpamOrBlocked ? Color.hkRed : Color.hkInk)
                        .lineLimit(isAccessibilitySize ? nil : 1)
                        .truncationMode(.tail)
                        .monospacedDigit()

                    Text(call.callerExcerpt)
                        .font(.system(size: 13.5))
                        .foregroundStyle(isUnread ? Color.hkInk : Color.hkInkSecondary)
                        .lineLimit(isAccessibilitySize ? nil : 2)
                        .fixedSize(horizontal: false, vertical: isAccessibilitySize)
                        .truncationMode(.tail)
                }
                .layoutPriority(1)

                Spacer(minLength: 6)

                HStack(spacing: 6) {
                    Text(Self.timeLabel(for: call.timestamp))
                        .font(.system(size: 12, weight: isUnread ? .semibold : .medium))
                        .foregroundStyle(isUnread ? Color.hkInk : Color.hkInkMuted)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .monospacedDigit()

                    if isUnread && !isSelected {
                        Circle()
                            .fill(Color.hkGreen)
                            .frame(width: 8, height: 8)
                    }
                }
            }

            if !call.tags.isEmpty {
                HStack(spacing: 6) {
                    ForEach(call.tags) { tag in
                        CallTagChip(tag: tag)
                    }
                }
            }

            if turnCount > 0 {
                HStack(spacing: 6) {
                    Image(systemName: "text.bubble")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.hkForest)
                    Text(String(localized: "Transcript • \(turnCount) turns"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.hkForest)
                    Spacer()
                    Text(isSelected ? String(localized: "Viewing") : String(localized: "Read →"))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(isSelected ? Color.hkForest : Color.hkInkSecondary)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(isSelected ? Color.hkGreen.opacity(0.10) : Color.hkWarmCanvas)
                )
            }
        }
        .padding(13)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(isSelected ? Color(red: 0.962, green: 0.978, blue: 0.968) : Color.white)
                .shadow(color: Color.black.opacity(isSelected ? 0.04 : 0.025), radius: 6, x: 0, y: 2)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(isSelected ? Color.hkForest.opacity(0.55) : Color.hkDivider, lineWidth: isSelected ? 1.5 : 1)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Self.accessibilitySummary(call: call, isUnread: isUnread))
    }

    static func accessibilitySummary(call: CallRecord, isUnread: Bool) -> String {
        let summary = "\(call.displayName), \(call.callerExcerpt), \(timeLabel(for: call.timestamp)), \(isUnread ? String(localized: "Unread") : String(localized: "Read"))"
        let tags = call.tags.map(\.localizedTitle)
        return ([summary] + tags).joined(separator: ", ")
    }

    static func timeLabel(for date: Date) -> String {
        let calendar = Calendar.current
        #if DEBUG
        if AppStoreScreenshotFixtures.isEnabled {
            let now = AppStoreScreenshotFixtures.now
            if calendar.isDate(date, inSameDayAs: now) {
                let minutes = Int(now.timeIntervalSince(date) / 60)
                if minutes < 1 { return String(localized: "now") }
                if minutes < 60 { return String(localized: "\(minutes)m ago") }
                return date.formatted(date: .omitted, time: .shortened)
            } else if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
                      calendar.isDate(date, inSameDayAs: yesterday) {
                return String(localized: "Yest.")
            } else {
                let weekday = date.formatted(.dateTime.weekday(.abbreviated))
                if let days = calendar.dateComponents([.day], from: date, to: now).day, days < 7 {
                    return weekday
                }
                return date.formatted(.dateTime.month(.abbreviated).day())
            }
        }
        #endif
        if calendar.isDateInToday(date) {
            let minutes = Int(Date().timeIntervalSince(date) / 60)
            if minutes < 1 { return String(localized: "now") }
            if minutes < 60 { return String(localized: "\(minutes)m ago") }
            return date.formatted(date: .omitted, time: .shortened)
        } else if calendar.isDateInYesterday(date) {
            return String(localized: "Yest.")
        } else {
            let weekday = date.formatted(.dateTime.weekday(.abbreviated))
            if let days = calendar.dateComponents([.day], from: date, to: Date()).day, days < 7 {
                return weekday
            }
            return date.formatted(.dateTime.month(.abbreviated).day())
        }
    }
}

/// Pure routing and validation policy for links tapped within historical call details
/// (including AttributedString telephone links in transcripts).
enum HistoricalCallLinkRouter {
    /// Validates whether a URL action is permitted given the presentation lease,
    /// current authorization context, and screenshot fixture status.
    /// If permitted, forwards the URL to `openEffect` and returns true.
    /// Otherwise, rejects the action and returns false.
    @discardableResult
    static func perform(
        url: URL,
        lease: HistoricalCallPresentationLease,
        currentAuth: CallAuthContext,
        isFixture: Bool,
        openEffect: (URL) -> Void
    ) -> Bool {
        guard !isFixture else { return false }
        guard lease.isValid(currentAuth: currentAuth) else { return false }
        openEffect(url)
        return true
    }
}

// MARK: - Call Detail View

struct CallDetailView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.openURL) private var openURL
    let lease: HistoricalCallPresentationLease
    let historyModel: CallHistoryModel
    var autoMarkRead: Bool = true

    @State private var appointmentConfirmed = false
    @State private var callerWasNotified = false
    @State private var isConfirming = false
    @State private var confirmError = ""

    private var isFixtureMode: Bool {
        #if DEBUG
        return AppStoreScreenshotFixtures.isEnabled
        #else
        return false
        #endif
    }

    private var call: CallRecord {
        historyModel.allCalls.first(where: { $0.id == lease.callId }) ?? lease.call
    }

    private var callerWasTexted: Bool {
        callerWasNotified || call.appointmentCallerNotified
    }

    private var appointmentStatus: String {
        appointmentConfirmed ? "confirmed" : (call.appointmentStatus ?? "")
    }

    var body: some View {
        let currentAuth = appState.currentAuthContext()

        if lease.isValid(currentAuth: currentAuth) {
            ScrollView {
                VStack(spacing: 16) {
                    callerHeader
                    primaryActions
                    callSummary
                    transcriptSection
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 72)
            }
            .environment(\.openURL, OpenURLAction { url in
                let auth = appState.currentAuthContext()
                let permitted = HistoricalCallLinkRouter.perform(
                    url: url,
                    lease: lease,
                    currentAuth: auth,
                    isFixture: isFixtureMode
                ) { targetURL in
                    openURL(targetURL)
                }
                return permitted ? .handled : .discarded
            })
            .background(Color.hkWarmCanvas.ignoresSafeArea())
            .navigationTitle(String(localized: "Details"))
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                guard autoMarkRead else { return }
                let auth = appState.currentAuthContext()
                if lease.isValid(currentAuth: auth) {
                    historyModel.markAsRead(callId: lease.callId, expectedAuth: lease.auth)
                }
            }
        } else {
            ContentUnavailableView(
                String(localized: "Call details unavailable"),
                systemImage: "phone.badge.questionmark",
                description: Text(String(localized: "This call is no longer in your history."))
            )
        }
    }

    private var callerHeader: some View {
        VStack(spacing: 10) {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(Color.hkSurface)
                        .frame(width: 56, height: 56)
                    Circle()
                        .strokeBorder(Color.hkDivider, lineWidth: 1)
                        .frame(width: 56, height: 56)
                    if !callerInitials.isEmpty {
                        Text(callerInitials)
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(Color.hkInk)
                    } else {
                        Image(systemName: "phone.fill")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(Color.hkInk)
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(call.displayName)
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(Color.hkInk)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)

                    Button {
                        let currentAuth = appState.currentAuthContext()
                        HistoricalCallLinkRouter.perform(
                            url: phoneURL(for: call.callerPhone),
                            lease: lease,
                            currentAuth: currentAuth,
                            isFixture: isFixtureMode
                        ) { targetURL in
                            openURL(targetURL)
                        }
                    } label: {
                        Text(call.formattedPhone)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(Color.hkInkSecondary)
                            .monospacedDigit()
                    }
                    .buttonStyle(.plain)

                    Text(detailTimestampLabel)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(Color.hkInkMuted)
                        .monospacedDigit()
                }

                Spacer(minLength: 8)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    StatusPill(title: outcomeText, systemImage: outcomeIcon, color: outcomeColor)
                    ForEach(call.tags) { tag in
                        CallTagChip(tag: tag)
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.hkDivider, lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }

    private var detailTimestampLabel: String {
        let relative = CallRow.timeLabel(for: call.timestamp)
        let clock = call.timestamp.formatted(date: .omitted, time: .shortened)
        if relative.hasSuffix("ago") || relative == String(localized: "now") {
            return String(localized: "Today • \(clock) (\(relative))")
        }
        return call.timestamp.formatted(date: .abbreviated, time: .shortened)
    }

    private var primaryActions: some View {
        VStack(spacing: 10) {
            if appointmentStatus == "pending_owner_confirmation" {
                appointmentRequestCard
                confirmAppointmentButton
                if !confirmError.isEmpty {
                    Text(confirmError)
                        .font(.footnote)
                        .foregroundStyle(Color.hkRed)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else if appointmentStatus == "confirmed" || appointmentStatus == "booked" {
                appointmentConfirmedCard
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    actionButton(title: String(localized: "Call Back"), systemImage: "phone.fill", destination: phoneURL(for: callbackPhone), isPrimary: appointmentStatus != "pending_owner_confirmation")
                    actionButton(title: String(localized: "Message"), systemImage: "message.fill", destination: messageURL(for: callbackPhone), isPrimary: false)
                }

                VStack(spacing: 10) {
                    actionButton(title: String(localized: "Call Back"), systemImage: "phone.fill", destination: phoneURL(for: callbackPhone), isPrimary: appointmentStatus != "pending_owner_confirmation")
                    actionButton(title: String(localized: "Message"), systemImage: "message.fill", destination: messageURL(for: callbackPhone), isPrimary: false)
                }
            }
        }
    }

    private var appointmentRequestCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let title = call.appointmentTitle, !title.isEmpty {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.hkInk)
            }
            Text(formattedAppointmentStart)
                .font(.headline)
                .foregroundStyle(Color.hkInk)
            Text(String(localized: "Adds this time to Google Calendar. Nothing is booked until you confirm."))
                .font(.footnote)
                .foregroundStyle(Color.hkInkSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.hkDivider, lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }

    private var appointmentConfirmedCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(String(localized: "Added to Google Calendar"), systemImage: "checkmark.circle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.hkGreen)
            if let title = call.appointmentTitle, !title.isEmpty {
                Text(title)
                    .font(.subheadline)
                    .foregroundStyle(Color.hkInk)
            }
            Text(formattedAppointmentStart)
                .font(.headline)
                .foregroundStyle(Color.hkInk)
            if callerWasTexted {
                Text(String(localized: "The caller was texted this time."))
                    .font(.footnote)
                    .foregroundStyle(Color.hkInkSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.hkDivider, lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }

    private var formattedAppointmentStart: String {
        guard let raw = call.appointmentStartTime, !raw.isEmpty else {
            return String(localized: "Requested time")
        }
        let withFractional = ISO8601DateFormatter()
        withFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let basic = ISO8601DateFormatter()
        basic.formatOptions = [.withInternetDateTime]
        if let date = withFractional.date(from: raw) ?? basic.date(from: raw) {
            return date.formatted(date: .abbreviated, time: .shortened)
        }
        return raw
    }

    private var confirmAppointmentButton: some View {
        Button {
            Task { await confirmAppointment() }
        } label: {
            Label(
                isConfirming ? String(localized: "Confirming…") : String(localized: "Confirm"),
                systemImage: "calendar.badge.checkmark"
            )
            .font(.system(size: 15, weight: .semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .background {
            Capsule()
                .fill(Color.hkGreen)
        }
        .disabled(isConfirming || AppStoreScreenshotFixtures.isEnabled)
        .accessibilityLabel(String(localized: "Confirm"))
        .accessibilityHint(formattedAppointmentStart)
    }

    private func confirmAppointment() async {
        guard !isConfirming else { return }
        #if DEBUG
        if AppStoreScreenshotFixtures.isEnabled { return }
        #endif
        let currentAuth = appState.currentAuthContext()
        guard lease.isValid(currentAuth: currentAuth) else {
            confirmError = String(localized: "Authentication required.")
            return
        }
        isConfirming = true
        confirmError = ""
        do {
            let notified = try await APIClient.shared.confirmAppointment(callSid: lease.callId, authContext: lease.auth)
            let postAuth = appState.currentAuthContext()
            guard lease.isValid(currentAuth: postAuth) else { return }
            _ = historyModel.applyAppointmentConfirmation(
                callId: lease.callId,
                callerNotified: notified,
                expectedAuth: lease.auth
            )
            callerWasNotified = notified
            appointmentConfirmed = true
            StoreReviewManager.shared.recordAppointmentConfirmed()
            StoreReviewManager.shared.requestReviewIfEligible()
        } catch let failure as AppointmentConfirmFailure {
            let postAuth = appState.currentAuthContext()
            guard lease.isValid(currentAuth: postAuth) else { return }
            confirmError = failure.localizedDescription
        } catch {
            let postAuth = appState.currentAuthContext()
            guard lease.isValid(currentAuth: postAuth) else { return }
            confirmError = String(localized: "Couldn't add this to Google Calendar. Try again.")
        }
        isConfirming = false
    }

    private var callSummary: some View {
        CallDetailSection(title: String(localized: "Call Summary"), systemImage: "phone.badge.waveform") {
            VStack(alignment: .leading, spacing: 8) {
                Text(call.callerExcerpt)
                    .font(.subheadline)
                    .foregroundStyle(Color.hkInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 2)
                if let callbackNumber = call.callbackNumber, callbackNumber != call.callerPhone {
                    Divider()
                    DetailRow(
                        title: String(localized: "Callback"),
                        value: PhoneFormatter.format(callbackNumber),
                        systemImage: "phone.arrow.up.right.fill",
                        tint: Color.hkGreen
                    )
                }
            }
        }
    }

    @ViewBuilder
    private var transcriptSection: some View {
        CallDetailSection(title: String(localized: "Call Transcript"), systemImage: "text.bubble") {
            if transcriptLines.isEmpty {
                Text(String(localized: "No transcript turns recorded for this call."))
                    .font(.subheadline)
                    .foregroundStyle(Color.hkInkSecondary)
                    .padding(.vertical, 8)
            } else {
                VStack(spacing: 12) {
                    ForEach(Array(transcriptLines.enumerated()), id: \.offset) { _, line in
                        TranscriptRow(line: line, isPersonalMode: appState.isPersonalMode)
                    }
                }
            }
        }
    }

    private func actionButton(title: String, systemImage: String, destination: URL, isPrimary: Bool) -> some View {
        Button {
            let currentAuth = appState.currentAuthContext()
            HistoricalCallLinkRouter.perform(
                url: destination,
                lease: lease,
                currentAuth: currentAuth,
                isFixture: isFixtureMode
            ) { targetURL in
                openURL(targetURL)
            }
        } label: {
            Label(title, systemImage: systemImage)
                .font(.system(size: 15, weight: .semibold))
        }
        .buttonStyle(HKDetailActionButtonStyle(isPrimary: isPrimary))
        .disabled(isFixtureMode)
        .accessibilityLabel(title)
    }

    private var callerInitials: String {
        let name = call.callerName
        guard !name.isEmpty else { return "" }
        let parts = name.split(separator: " ")
        if parts.count >= 2 {
            return "\(parts[0].prefix(1))\(parts[1].prefix(1))".uppercased()
        }
        return String(name.prefix(2)).uppercased()
    }

    private var callbackPhone: String {
        call.callbackNumber ?? call.callerPhone
    }

    private var transcriptLines: [String] {
        call.transcript
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private var displayOutcome: DuoLayoutPolicy.CallDisplayOutcome {
        DuoLayoutPolicy.displayOutcome(
            outcome: call.outcome,
            voicemailURL: call.voicemailURL,
            hasMultiTurnMessage: call.hasMessage
        )
    }

    private var outcomeText: String {
        switch displayOutcome {
        case .answered:  return String(localized: "Answered")
        case .screened:  return String(localized: "AI Screened")
        case .voicemail: return String(localized: "Voicemail")
        case .ignored:   return String(localized: "Ignored")
        case .blocked:   return String(localized: "Blocked")
        }
    }

    private var outcomeIcon: String {
        switch displayOutcome {
        case .answered:  return "phone.fill"
        case .screened:  return "phone.badge.checkmark"
        case .voicemail: return "recordingtape"
        case .ignored:   return "phone.arrow.down.left"
        case .blocked:   return "hand.raised.fill"
        }
    }

    private var outcomeColor: Color {
        switch displayOutcome {
        case .answered:  return .hkGreen
        case .screened:  return .hkForest
        case .voicemail: return .hkInk
        case .ignored:   return .hkOrange
        case .blocked:   return .hkRed
        }
    }

    private func phoneURL(for phone: String) -> URL {
        let digits = phone.filter { $0.isNumber || $0 == "+" }
        return URL(string: "tel://\(digits)")!
    }

    private func messageURL(for phone: String) -> URL {
        let digits = phone.filter { $0.isNumber || $0 == "+" }
        return URL(string: "sms:\(digits)")!
    }
}

private struct CallDetailSection<Content: View>: View {
    let title: String
    let systemImage: String
    private let content: Content

    init(title: String, systemImage: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.systemImage = systemImage
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title.uppercased(), systemImage: systemImage)
                .font(.system(size: 11, weight: .bold))
                .tracking(0.6)
                .foregroundStyle(Color.hkInkMuted)

            VStack(alignment: .leading, spacing: 0) {
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color.hkDivider, lineWidth: 1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct StatusPill: View {
    let title: String
    let systemImage: String
    let color: Color

    var body: some View {
        Label(title, systemImage: systemImage)
            .font(.footnote.weight(.semibold))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(color.opacity(0.12), in: Capsule())
            .accessibilityElement(children: .combine)
    }
}

private struct DetailRow: View {
    let title: String
    let value: String
    let systemImage: String
    let tint: Color

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: systemImage)
                .font(.body)
                .foregroundStyle(tint)
                .frame(width: 24)

            Text(title)
                .font(.body)

            Spacer(minLength: 16)

            Text(value)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 9)
        .accessibilityElement(children: .combine)
    }
}

private struct HKDetailActionButtonStyle: ButtonStyle {
    let isPrimary: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(maxWidth: .infinity, minHeight: 46)
            .foregroundStyle(isPrimary ? Color.white : Color.hkInk)
            .background {
                Capsule()
                    .fill(isPrimary
                          ? Color.hkForest.opacity(configuration.isPressed ? 0.85 : 1.0)
                          : Color.white.opacity(configuration.isPressed ? 0.75 : 1.0))
            }
            .overlay {
                if !isPrimary {
                    Capsule()
                        .stroke(Color.hkDivider, lineWidth: 1)
                }
            }
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct TranscriptRow: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    let line: String
    var isPersonalMode: Bool = false

    private var speaker: String {
        if line.hasPrefix("Caller:") { return "Caller" }
        if line.hasPrefix("Kevin:") { return "Kevin" }
        return ""
    }

    private var text: String {
        if let range = line.range(of: ": ") {
            return String(line[range.upperBound...])
        }
        return line
    }

    private var linkedText: AttributedString {
        var result = AttributedString(text)
        let pattern = #"[\+]?[\d][\d\s\-\.\(\)]{5,}[\d]"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return result }
        let nsText = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))
        for match in matches {
            guard let swiftRange = Range(match.range, in: text) else { continue }
            let phone = String(text[swiftRange])
            let digits = phone.filter { $0.isNumber || $0 == "+" }
            if let attrRange = result.range(of: phone),
               let url = URL(string: "tel://\(digits)") {
                result[attrRange].link = url
            }
        }
        return result
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if isKevin {
                Spacer(minLength: 36)
            }

            if isCaller {
                speakerAvatar
            }

            VStack(alignment: isKevin ? .trailing : .leading, spacing: 4) {
                if !speaker.isEmpty {
                    Text(isKevin
                         ? DuoLayoutPolicy.kevinTranscriptLabel(isPersonalMode: isPersonalMode)
                         : String(localized: "CALLER"))
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.5)
                        .foregroundStyle(.secondary)
                }

                Text(linkedText)
                    .font(.subheadline)
                    .foregroundStyle(isKevin ? .white : Color.hkInk)
                    .textSelection(.enabled)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(
                        isKevin
                            ? Color(red: 0.098, green: 0.090, blue: 0.086)
                            : Color(red: 0.980, green: 0.969, blue: 0.949),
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

            if isKevin {
                speakerAvatar
            }

            if !isKevin {
                Spacer(minLength: 36)
            }
        }
        .frame(maxWidth: .infinity, alignment: isKevin ? .trailing : .leading)
        .accessibilityElement(children: .combine)
    }

    private var isKevin: Bool {
        speaker == "Kevin"
    }

    private var isCaller: Bool {
        speaker == "Caller"
    }

    private var speakerAvatar: some View {
        ZStack {
            Circle()
                .fill(
                    isKevin
                        ? Color(red: 0.176, green: 0.353, blue: 0.263).opacity(0.14)
                        : Color(red: 0.949, green: 0.925, blue: 0.894)
                )
                .frame(width: 30, height: 30)

            if isKevin {
                Image(systemName: "waveform")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color(red: 0.176, green: 0.353, blue: 0.263))
            } else {
                Image(systemName: "person.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
        }
    }
}
