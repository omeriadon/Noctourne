//
//  LuminareContentView.swift
//  Noctourne
//
//  Created by Adon Omeri on 17/5/2025.
//

import Luminare
import SwiftUI

struct LuminareContentView: View {
	@ObservedObject var podcastsManager = PodcastsManager.shared

	@ObservedObject var luminareManager = LuminareManager.shared

	@Default(.playingEpisode) var playingEpisode

	@State var searchText: String = ""

	var body: some View {
		LuminareDividedStack {
			LuminarePane {
				HStack {
					Spacer()

					if luminareManager.searchSelectedPodcast != nil {
						Button {
							Task { @MainActor in
								luminareManager.searchSelectedPodcast = nil
							}
						} label: {
							Image(systemName: "chevron.left")
						}
						.frame(width: 12, height: 12)
						.padding(.trailing, 4)
						.buttonStyle(LuminareCompactButtonStyle())
					}
				}
			} content: {
				LuminareSidebar {
					LuminareTextField("Search for Podcasts...", text: $searchText, onSubmit: {
						if !searchText.isEmpty {
							Task {
								podcastsManager.searchedPodcasts = await podcastsManager
									.searchPodcasts(term: searchText)
							}
						}
					})
					.modifier(LuminareBordered())

					LuminareSidebarSection(
						"Podcasts",
						selection: $luminareManager.currentTab,
						items: luminareManager.podcastTabs
					)
					LuminareSidebarSection(
						"Noctourne",
						selection: $luminareManager.currentTab,
						items: luminareManager.noctourneTabs
					)
				}
			}
			.scrollDisabled(true)
			.frame(width: 250)

			// CONTENT AREA
			LuminarePane {
				HStack {
					luminareManager.currentTab.iconView()

					Text(luminareManager.currentTab.title)
						.font(.title2)

					Spacer()
				}

			} content: {
				luminareManager.currentTab.view()
					.transition(.opacity.animation(.easeInOut(duration: 0.1)))
			}

			.frame(minWidth: 800)
		}
		.frame(height: 500)
		.onChange(of: searchText) { _, newValue in
			if newValue.isEmpty {
				luminareManager.currentTab = .home
			} else {
				luminareManager.currentTab = .search
				Task {
					podcastsManager.searchedPodcasts = await podcastsManager.searchPodcasts(term: searchText)
				}
			}
		}
		.onAppear {
			Task {
				await podcastsManager.refreshAllPodcasts()
			}
		}
	}
}

#Preview {
	LuminareContentView()
}
