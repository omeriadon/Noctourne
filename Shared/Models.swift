//
//  Models.swift
//  Noctourne
//
//  Created by Adon Omeri on 19/5/2025.
//

import Foundation
import SwiftData
import SwiftUI

public struct PodcastSearchResponse: Decodable {
	let resultCount: Int
	let results: [PodcastResponse]
}

public struct PodcastResponse: Decodable, Hashable {
	let collectionId: Int
	let trackId: Int
	let artistName: String
	let collectionName: String
	let trackName: String
	let feedUrl: String
	let artworkUrl30: String
	let artworkUrl60: String
	let artworkUrl100: String
	let artworkUrl600: String
	let releaseDate: String
	let trackCount: Int
	let primaryGenreName: String
	let genres: [String]
}

@Model
public class PodcastModel: Identifiable, Equatable, Hashable {
	public var id: String {
		showName + showID.description
	}

	var showID: Int
	var showName: String
	var artistName: String
	var feedURL: String
	var artworkURL: String
	var genres: [String]
	var trackCount: Int

	var automaticallyDownload: Bool = false
	var isSubscribed: Bool = false

	init(
		showID: Int,
		showName: String,
		artistName: String,
		feedURL: String,
		artworkURL: String,
		automaticallyDownload: Bool = false,
		isSubscribed: Bool = false,
		genres: [String] = [],
		trackCount: Int

	) {
		self.showID = showID
		self.showName = showName
		self.artistName = artistName
		self.feedURL = feedURL
		self.artworkURL = artworkURL
		self.automaticallyDownload = automaticallyDownload
		self.isSubscribed = isSubscribed
		self.genres = genres
		self.trackCount = trackCount
	}
}

extension PodcastResponse {
	@MainActor func toPodcastModel() -> PodcastModel {
		let context = PodcastsManager.shared.modelContainer.mainContext

		let collectionId = collectionId
		let existingPodcast = try? context.fetch(
			FetchDescriptor<PodcastModel>(
				predicate: #Predicate<PodcastModel> { podcast in
					podcast.showID == collectionId
				}
			)
		).first

		return PodcastModel(
			showID: self.collectionId,
			showName: collectionName,
			artistName: artistName,
			feedURL: feedUrl, // Correctly use feedUrl from response
			artworkURL: artworkUrl600, // Use artwork URL from response
			automaticallyDownload: existingPodcast?.automaticallyDownload ?? false,
			isSubscribed: existingPodcast?.isSubscribed ?? false,
			genres: genres,
			trackCount: trackCount
		)
	}
}

/// A model representing a podcast episode
public struct Episode: Identifiable, Equatable, Hashable, Codable {
	public var id: String {
		podcastName + title + podcastId.description
	}

	var title: String
	var desc: String
	var pubDate: Date
	var duration: TimeInterval
	var audioURL: URL
	var imageURL: URL?
	var podcastName: String
	var podcastId: Int

	var bookmarked: Bool = false

	var progressListenedTo: TimeInterval

	var downloadState: DownloadState
}

/// A model representing a podcast episode
@Model
public class EpisodeModel: Identifiable, Equatable, Hashable {
	public var id: String {
		podcastName + title + podcastId.description
	}

	var title: String
	var desc: String
	var pubDate: Date
	var duration: TimeInterval
	var audioURL: URL
	var imageURL: URL?
	var podcastName: String
	var podcastId: Int
	var filePath: String? // Added property to store local file path

	var bookmarked: Bool = false

	var progressListenedTo: TimeInterval

	var fileSize: Int64?

	var downloadState: DownloadState

	init(
		title: String,
		desc: String,
		pubDate: Date,
		duration: TimeInterval,
		audioURL: URL,
		imageURL: URL? = nil,
		podcastName: String,
		podcastId: Int,
		bookmarked: Bool,
		progressListenedTo: TimeInterval,
		downloadState: DownloadState,
		filePath: String? = nil, // Added parameter with default value
		fileSize: Int64? = nil,
		genres _: [String] = []
	) {
		self.title = title
		self.desc = desc
		self.pubDate = pubDate
		self.duration = duration
		self.audioURL = audioURL
		self.imageURL = imageURL
		self.podcastName = podcastName
		self.podcastId = podcastId
		self.bookmarked = bookmarked
		self.progressListenedTo = progressListenedTo
		self.downloadState = downloadState
		self.filePath = filePath
		self.fileSize = fileSize
	}
}

public enum DownloadState: Codable, Identifiable, Equatable, Hashable {
	public var id: UUID {
		UUID()
	}

	case notDownloaded
	case queued
	case downloading(progress: Double)
	case downloaded(localURL: URL)
	case failed(error: String)
}

public extension PodcastModel {
	/// Checks if this podcast model is currently subscribed in the database
	/// Must be called from an @MainActor context
	@MainActor
	func isCurrentlySubscribed() -> Bool {
		do {
			return try PodcastsManager.shared.isSubscribed(showId: showID)
		} catch {
			return false
		}
	}

	/// Updates podcast subscription status
	/// - Parameters:
	///   - podcastModel: The podcast model to update
	///   - subscribe: Whether to subscribe (true) or unsubscribe (false)
	/// - Returns: True if successfully updated
	@discardableResult
	@MainActor
	func updateSubscription(subscribe: Bool) -> Bool {
		do {
			return try PodcastsManager.shared.updateSubscription(self, subscribe: subscribe)
		} catch {
			return false
		}
	}

	/// Sets auto-download setting for this podcast
	@discardableResult
	@MainActor
	func setAutoDownload(enabled: Bool) -> Bool {
		do {
			return try PodcastsManager.shared.setAutoDownload(
				for: showID, autoDownload: enabled
			)
		} catch {
			return false
		}
	}
}
