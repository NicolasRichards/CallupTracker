//
//  ContentView.swift
//  MLBCallups
//
//  Created by Nicolas Richards on 2/20/26.
//

import SwiftUI
import Combine

struct ContentView: View {
    @StateObject private var viewModel = TrackerViewModel()
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.scenePhase) private var scenePhase
    @State private var now: Date = Date()
    @State private var showingAbout = false

    private var gridColumns: [GridItem] {
        #if os(macOS)
        return [GridItem(.adaptive(minimum: 280, maximum: 360), spacing: 12, alignment: .top)]
        #else
        if horizontalSizeClass == .compact {
            return [GridItem(.flexible())]
        } else {
            return [GridItem(.adaptive(minimum: 300, maximum: 500), spacing: 12, alignment: .top)]
        }
        #endif
    }

    var body: some View {
        VStack(spacing: 0) {
            dateNavBar
            rateLimitBanner
            incompleteBanner
            Divider()
            contentArea
        }
        #if os(macOS)
        .frame(minWidth: 600, minHeight: 500)
        #endif
        .onChange(of: scenePhase, initial: true) { oldPhase, phase in
            if phase == .active {
                viewModel.sceneBecameActive()
            } else if oldPhase == .active {
                viewModel.sceneLeftActive()
            }
        }
        .sheet(isPresented: $showingAbout) {
            AboutView()
        }
    }

    // MARK: - Rate Limit Banner

    @ViewBuilder
    private var rateLimitBanner: some View {
        if let until = viewModel.brefRateLimitUntil, until > now {
            // TimelineView drives the countdown — no Timer publisher gets
            // re-created on every body evaluation.
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let secondsRemaining = max(0, Int(until.timeIntervalSince(context.date)))
                let minutes = secondsRemaining / 60
                let seconds = secondsRemaining % 60

                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.yellow)
                    Text("Baseball Reference is rate limiting this app. Rookie eligibility may be incomplete. Try again in \(minutes)m \(String(format: "%02d", seconds))s.")
                        .font(.caption)
                        .foregroundStyle(.primary)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Color.yellow.opacity(0.18))
                .onChange(of: secondsRemaining) { _, remaining in
                    // Keep `now` fresh so the banner's visibility condition
                    // re-evaluates and it disappears when the window expires.
                    if remaining <= 0 { now = Date() }
                }
            }
        }
    }

    // MARK: - Incomplete Banner

    @ViewBuilder
    private var incompleteBanner: some View {
        if viewModel.isIncomplete, case .loaded = viewModel.loadingState {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.yellow)
                Text("Some call-ups couldn't load, so this list may be incomplete.")
                    .font(.caption)
                    .foregroundStyle(.primary)
                Spacer()
                Button("Retry") { viewModel.loadCards() }
                    .font(.caption.bold())
                    .buttonStyle(.borderless)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Color.yellow.opacity(0.18))
        }
    }

    // MARK: - Content

    @ViewBuilder
    private var contentArea: some View {
        let displayed = viewModel.filteredCards
        switch viewModel.loadingState {
        case .loading:
            ProgressView("Loading call-ups…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)

        case .empty:
            ScrollView {
                EmptyStateView(
                    icon: "figure.baseball",
                    title: "No call-ups",
                    message: "No players were called up on \(viewModel.displayDate). Try another date or check back during the MLB season (April–October)."
                )
            }

        case .error(let message):
            ScrollView {
                EmptyStateView(
                    icon: "exclamationmark.triangle",
                    title: "Could not load data",
                    message: message
                )
                Button("Retry") { viewModel.loadCards() }
                    .buttonStyle(.bordered)
                    .padding(.top, 16)
            }

        case .loaded:
            if displayed.isEmpty {
                ScrollView {
                    EmptyStateView(
                        icon: "person.crop.circle.badge.questionmark",
                        title: "No call-ups for \(viewModel.selectedTeam?.abbreviation ?? "this team")",
                        message: "No players from \(viewModel.selectedTeam?.name ?? "this team") were called up on \(viewModel.displayDate)."
                    )
                }
            } else {
                tieredCallupList(displayed)
            }

        case .idle:
            Spacer()
        }
    }

    // MARK: - Tiered Layout

    @ViewBuilder
    private func tieredCallupList(_ cards: [PlayerCard]) -> some View {
        let debut           = cards.filter { $0.callupBucket == .mlbDebut }
        let firstThisYear   = cards.filter { $0.callupBucket == .firstCallupThisYear }
        let alreadyThisYear = cards.filter { $0.callupBucket == .alreadyCalledUpThisYear }
        let notEligible     = cards.filter { $0.callupBucket == .notEligible }
        let rateLimited     = cards.filter { $0.callupBucket == .brefRateLimited }

        #if os(iOS)
        if horizontalSizeClass == .compact {
            List {
                callupListSection(title: "MLB Debut", cards: debut)
                callupListSection(title: "Eligible — First Call-Up This Year", cards: firstThisYear)
                callupListSection(title: "Eligible — Called Up Already This Year", cards: alreadyThisYear)
                callupListSection(title: "Not Eligible", cards: notEligible)
                callupListSection(title: "B-Ref Rate Limited", cards: rateLimited)
            }
            .listStyle(.plain)
        } else {
            tieredGrid(debut: debut, firstThisYear: firstThisYear,
                       alreadyThisYear: alreadyThisYear, notEligible: notEligible, rateLimited: rateLimited)
        }
        #else
        tieredGrid(debut: debut, firstThisYear: firstThisYear,
                   alreadyThisYear: alreadyThisYear, notEligible: notEligible, rateLimited: rateLimited)
        #endif
    }

    @ViewBuilder
    private func tieredGrid(debut: [PlayerCard], firstThisYear: [PlayerCard],
                            alreadyThisYear: [PlayerCard], notEligible: [PlayerCard],
                            rateLimited: [PlayerCard]) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                callupGridSection(title: "MLB Debut", cards: debut)
                callupGridSection(title: "Eligible — First Call-Up This Year", cards: firstThisYear)
                callupGridSection(title: "Eligible — Called Up Already This Year", cards: alreadyThisYear)
                callupGridSection(title: "Not Eligible", cards: notEligible)
                callupGridSection(title: "B-Ref Rate Limited", cards: rateLimited)
            }
            .padding(16)
        }
    }

    @ViewBuilder
    private func callupGridSection(title: String, cards: [PlayerCard]) -> some View {
        if !cards.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(title)
                        .font(.title2.bold())
                    Text("\(cards.count)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                LazyVGrid(columns: gridColumns, spacing: 12) {
                    ForEach(cards) { card in
                        PlayerCardView(card: card)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func callupListSection(title: String, cards: [PlayerCard]) -> some View {
        if !cards.isEmpty {
            Section(title) {
                ForEach(cards) { card in
                    PlayerCardView(card: card)
                        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                }
            }
        }
    }

    // MARK: - Nav Bar

    private var dateNavBar: some View {
        HStack(spacing: horizontalSizeClass == .compact ? 6 : 8) {
            Button(action: viewModel.goToPreviousDay) {
                Image(systemName: "chevron.left")
            }
            .buttonStyle(.bordered)

            DatePicker(
                "",
                selection: $viewModel.selectedDate,
                in: ...viewModel.latestDate,
                displayedComponents: .date
            )
            .labelsHidden()
            .datePickerStyle(.compact)
            // Wins the width contest against the trailing controls, so the
            // date keeps its long form ("Sep 7, 2026") instead of "9/7/26".
            .layoutPriority(1)
            .onChange(of: viewModel.selectedDate) {
                viewModel.loadCards()
            }

            Button(action: viewModel.goToNextDay) {
                Image(systemName: "chevron.right")
            }
            .buttonStyle(.bordered)
            .disabled(viewModel.isAtToday)

            Spacer(minLength: 0)

            // Team filter
            Menu {
                Button {
                    viewModel.selectedTeamID = nil
                } label: {
                    if viewModel.selectedTeamID == nil {
                        Label("All Teams", systemImage: "checkmark")
                    } else {
                        Text("All Teams")
                    }
                }
                Divider()
                ForEach(MLBAPIClient.allTeams) { team in
                    Button {
                        viewModel.selectedTeamID = team.id
                    } label: {
                        if viewModel.selectedTeamID == team.id {
                            Label(team.name, systemImage: "checkmark")
                        } else {
                            Text(team.name)
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "line.3.horizontal.decrease.circle\(viewModel.selectedTeamID != nil ? ".fill" : "")")
                    if let team = viewModel.selectedTeam {
                        Text(team.abbreviation)
                            .font(.caption.bold())
                            .fixedSize()
                    }
                }
                .foregroundStyle(viewModel.selectedTeamID != nil ? Color.accentColor : Color.secondary)
            }
            .buttonStyle(.bordered)

            if case .loaded = viewModel.loadingState {
                countLabel
                    // Offered all the room the date and buttons don't need
                    .layoutPriority(0.5)
            }

            Button { showingAbout = true } label: {
                Image(systemName: "info.circle")
                    .font(.title3)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("About")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        // Any larger and the bar is wider than the screen, which pushes the
        // back arrow and info button off its edges.
        .dynamicTypeSize(...(horizontalSizeClass == .compact ? DynamicTypeSize.xxLarge : .accessibility1))
    }

    /// The number of call-ups, as large as fits on one line beside the date
    /// and buttons, or left out if even the smallest doesn't. At a fixed size
    /// it pushed the bar's ends to the edges of narrower iPhones.
    private var countLabel: some View {
        let count = viewModel.filteredCards.count
        let label = Text("\(count) call-up\(count == 1 ? "" : "s")")
        return ViewThatFits(in: .horizontal) {
            label.font(.subheadline)
            label.font(.footnote)
            label.font(.caption)
            label.font(.caption2)
            Color.clear.frame(width: 0, height: 0)
        }
        .foregroundStyle(.secondary)
    }
}
