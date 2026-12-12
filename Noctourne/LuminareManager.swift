//
//  LuminareManager.swift
//  Ponder
//
//  Created by Adon Omeri on 29/4/2025.
//

import Defaults
import Luminare
import SwiftUI

extension String: @retroactive Identifiable {
	public var id: String {
		self
	}
}

@MainActor
class LuminareManager: ObservableObject {
	static let shared = LuminareManager()

	@Published var currentTab: Tab = .home
	@Published var searchSelectedPodcast: PodcastModel? = nil

	let noctourneTabs: [Tab] = Tab.Noctourne
	let podcastTabs: [Tab] = Tab.Podcasts

	static var luminare: LuminareWindow?

	static func open() {
		if luminare == nil {
			luminare = LuminareWindow(blurRadius: 20) {
				LuminareContentView()
			}
			luminare?.center()
		}

		luminare?.show()

		AppDelegate.isActive = true
		NSApp.setActivationPolicy(.regular)
	}

	static func fullyClose() {
		luminare?.close()
		luminare = nil
	}
}

enum Tab: LuminareTabItem, CaseIterable {
	var id: String {
		title
	}

	case home
	case bookmarks
	case downloads
	case search

	case settings
	case about

	var title: String {
		switch self {
			case .home: .init(localized: "Home", defaultValue: "Home")
			case .bookmarks: .init(localized: "Bookmarks", defaultValue: "Bookmarks")
			case .downloads: .init(localized: "Downloads", defaultValue: "Downloads")
			case .search: .init(localized: "Search", defaultValue: "Search")
			case .settings: .init(localized: "Settings", defaultValue: "Settings")
			case .about: .init(localized: "About", defaultValue: "About")
		}
	}

	var icon: Image {
		switch self {
			case .home:
				Image(systemName: "house")
			case .bookmarks:
				Image(systemName: "bookmark")
			case .downloads:
				Image(systemName: "arrow.down.circle")
			case .search:
				Image(systemName: "magnifyingglass")
			case .settings:
				Image(systemName: "gearshape")
			case .about:
				Image(systemName: "info.circle")
		}
	}

	/// Figure out what this means
	var showIndicator: Bool {
		true
	}

	@MainActor @ViewBuilder func view() -> some View {
		switch self {
			case .home:
				Text(title)

			//                HomeView()
			case .bookmarks:
				Text(title)

			//                BookmarksView()
			case .downloads:
				Text(title)

			//                DownloadsView()
			case .search:
				SearchView(searchedPodcasts: PodcastsManager.shared.searchedPodcasts)

			case .settings:
				Text(title)
//                SettingsView()

			case .about:
				Text(title)
				//                AboutView()
		}
	}

	static let Noctourne: [Tab] = [.settings, .about]
	static let Podcasts: [Tab] = [.home, .bookmarks, .downloads, .search]
}
