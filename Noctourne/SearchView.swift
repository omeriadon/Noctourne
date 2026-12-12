//
//  SearchView.swift
//  Noctourne
//
//  Created by Adon Omeri on 19/5/2025.
//

import Luminare
import SwiftUI

let fastAnimation: Animation = .easeOut(duration: 0.1)

struct SearchView: View {
	let columns = [
		GridItem(.flexible()),
		GridItem(.flexible()),
		GridItem(.flexible()),
	]

	var searchedPodcasts: PodcastSearchResponse

	@ObservedObject var luminareManager = LuminareManager.shared

	@ObservedObject var podcastsManager = PodcastsManager.shared

	@State var episodesList: PodcastSearchResponse? = nil

	var body: some View {
		Group {
			if let searchPodcast = luminareManager.searchSelectedPodcast {
				HStack(alignment: .top) {
					AsyncImage(url: URL(string: searchPodcast.artworkURL)) { image in
						image
							.resizable()
							.frame(width: 200, height: 200)
					} placeholder: {
						ProgressView()
							.scaleEffect(0.5)
							.frame(width: 100, height: 100)
					}
					.clipShape(RoundedRectangle(cornerRadius: 10))

					VStack(alignment: .leading) {
						HStack(alignment: .top) {
							VStack(alignment: .leading) {
								Spacer()
									.frame(height: 5)

								Text(searchPodcast.showName)
									.font(.largeTitle)
									.bold()
									.fontDesign(.rounded)
								Text(searchPodcast.artistName)
									.font(.title)
									.fontDesign(.rounded)

								Spacer()
							}

							Spacer()

							Group {
								if luminareManager.searchSelectedPodcast?.isSubscribed ?? false {
									HStack {
										Button {
											searchPodcast.updateSubscription(subscribe: false)
										} label: {
											Label("Unsubscribe", systemImage: "minus.square")
										}
										.buttonStyle(LuminareDestructiveButtonStyle())
										.frame(width: 130, height: 45)

										LuminareToggle("Automatically Download New Episodes", isOn: Binding(
											get: {
												searchPodcast.automaticallyDownload
											},
											set: {
												luminareManager.searchSelectedPodcast?.setAutoDownload(enabled: $0)
											}
										))
									}
								} else {
									HStack {
										Button {
											searchPodcast.updateSubscription(subscribe: true)
										} label: {
											Label("Subscribe", systemImage: "plus.square")
										}
										.buttonStyle(LuminareButtonStyle())
										.frame(width: 150, height: 50)

										LuminareToggle("Automatically Download New Episodes", isOn: Binding(
											get: {
												searchPodcast.automaticallyDownload
											},
											set: {
												luminareManager.searchSelectedPodcast?.setAutoDownload(enabled: $0)
											}
										))
										.hidden()
									}
								}
							}
							.contentTransition(.numericText())
							.animation(
								.easeInOut,
								value: luminareManager.searchSelectedPodcast?.isSubscribed
							)
						}

						HStack {
							Text("\(searchPodcast.trackCount)")
								.fontDesign(.rounded)

							Spacer()
								.frame(width: 10)

							HStack {
								ForEach(searchPodcast.genres, id: \.self) { genre in
									Text(genre)
										.fontDesign(.rounded)

									Spacer()
										.frame(width: 7, height: 1)
								}
							}
						}
						.padding()
					}
				}

				LuminarePane {} content: {}

			} else {
				HStack {
					Text(searchedPodcasts.resultCount.description + " results")
					Spacer()
				}
				ForEach(searchedPodcasts.results, id: \.self) { podcast in
					Button {
						luminareManager.searchSelectedPodcast = podcast.toPodcastModel()

					} label: {
						LuminareSection {
							HStack {
								AsyncImage(url: URL(string: podcast.artworkUrl600)) { image in
									image
										.resizable()
										.frame(width: 100, height: 100)

								} placeholder: {
									ProgressView()
										.scaleEffect(0.5)
										.frame(width: 100, height: 100)
								}
								.clipShape(RoundedRectangle(cornerRadius: 10))

								VStack(alignment: .leading) {
									Text(podcast.collectionName)
										.font(.title3)
										.fontDesign(.rounded)

									Text(podcast.artistName)
										.fontDesign(.rounded)
								}

								Spacer()

								VStack(alignment: .trailing) {
									ForEach(podcast.genres) { genre in
										Text(genre)
											.fontDesign(.rounded)
									}
								}
								.padding()
							}
						}
					}
					.clipShape(RoundedRectangle(cornerRadius: 12))
				}
			}
		}
		.onChange(of: luminareManager.searchSelectedPodcast) { _, newValue in
			if newValue != nil {
				episodesList = podcastsManager.fetchRSSFeed(urlString: newValue)
			}
		}
	}
}

#Preview {}
