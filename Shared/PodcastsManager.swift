//
//  PodcastsManager.swift
//  Noctourne
//
//  Created by Adon Omeri on 17/5/2025.
//

import Combine
import Defaults
import FeedKit
import Foundation
import SwiftData
import SwiftUICore

typealias Defaults = _Defaults
typealias Default = _Default

extension Defaults.Keys {
	static let playingEpisode = Key<String?>("playingEpisode", default: nil)
}

@MainActor
public class PodcastsManager: ObservableObject {
	static let shared = PodcastsManager()

	public let modelContainer: ModelContainer
	private var downloadTasks: [String: Task<Void, Error>] = [:]
	private var downloadProgressPublishers: [String: CurrentValueSubject<Double, Never>] = [:]

	@Published var searchedPodcasts: PodcastSearchResponse = .init(resultCount: 0, results: [])
	@Published var currentDownloads: [String: DownloadState] = [:]

	private init() {
		do {
			modelContainer = try ModelContainer(
				for: PodcastModel.self, EpisodeModel.self
			)
		} catch {
			fatalError("Failed to create ModelContainer: \(error)")
		}
	}

	/// Searches for podcasts using the iTunes API.
	/// - Parameter term: The search term to find podcasts
	/// - Returns: A PodcastSearchResponse containing matching podcasts
	public func searchPodcasts(term: String) async -> PodcastSearchResponse {
		let encodedTerm = term.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
		let urlString = "https://itunes.apple.com/search?media=podcast&term=\(encodedTerm)"

		guard let url = URL(string: urlString) else {
			return .init(resultCount: 0, results: [])
		}

		do {
			let (data, _) = try await URLSession.shared.data(from: url)
			return try JSONDecoder().decode(PodcastSearchResponse.self, from: data)
		} catch {
			return .init(resultCount: 0, results: [])
		}
	}

	/// Fetches podcast episodes from a feed URL.
	/// - Parameter feedUrl: The URL of the podcast RSS feed
	/// - Returns: An array of RSS feed items representing episodes
	public func fetchEpisodes(from feedURL: URL) async throws -> [RSSFeedItem]? {
		let feed = try await Feed(url: feedURL)

		switch feed {
			case let .rss(rssFeed):
				return rssFeed.channel?.items
			default:
				return nil
		}
	}

	/// Fetches the full RSS feed from a URL string.
	/// - Parameter urlString: The URL string of the RSS feed
	/// - Returns: The parsed RSS feed
	public func fetchRSSFeed(urlString: String) async throws -> Feed? {
		try await Feed(urlString: urlString)
	}

	/// Converts RSS feed items to Episode objects
	/// - Parameters:
	///   - items: RSS feed items to convert
	///   - podcastName: The name of the podcast
	///   - podcastId: The unique identifier for the podcast
	/// - Returns: Array of Episode objects
	public func convertToEpisodes(
		items: [RSSFeedItem],
		podcastName: String,
		podcastId: Int
	) -> [Episode] {
		items.compactMap { item -> Episode? in
			guard let title = item.title,
			      let pubDate = item.pubDate,
			      let enclosure = item.enclosure,
			      let audioUrlString = enclosure.attributes?.url,
			      let audioUrl = URL(string: audioUrlString)
			else {
				return nil
			}

			// Extract duration in seconds from iTunes duration or enclosure
			// length
			let duration: TimeInterval = item.iTunes?.duration ?? 0

			// Get episode image or use podcast image
			let imageUrl = item.iTunes?.image?.attributes?.href
				.flatMap { URL(string: $0) }

			return Episode(
				title: title,
				desc: item.description ?? "",
				pubDate: pubDate,
				duration: duration,
				audioURL: audioUrl,
				imageURL: imageUrl,
				podcastName: podcastName,
				podcastId: podcastId,
				bookmarked: false,
				progressListenedTo: 0,
				downloadState: .notDownloaded
			)
		}
	}

	public func downloadEpisode(
		_ episode: Episode,
		progressHandler: @escaping (DownloadState) -> Void,
		completion: @escaping (Result<DownloadState, Error>) -> Void
	) {
		currentDownloads[episode.id] = .queued
		progressHandler(.queued)

		Task {
			do {
				let destination =
					try await self
						.downloadFile(from: episode.audioURL, episodeId: episode.id) { progress in
							let state = DownloadState.downloading(progress: progress)
							progressHandler(state)
							self.currentDownloads[episode.id] = state
						}

				// Save metadata to SwiftData
				let attributes = try FileManager.default.attributesOfItem(atPath: destination.path)
				let fileSize = attributes[.size] as? Int64 ?? 0

				let downloadedEpisodeModel = EpisodeModel(
					title: episode.title,
					desc: episode.desc,
					pubDate: episode.pubDate,
					duration: episode.duration,
					audioURL: destination,
					imageURL: episode.imageURL,
					podcastName: episode.podcastName,
					podcastId: episode.podcastId,
					bookmarked: false,
					progressListenedTo: 0,
					downloadState: .downloaded(localURL: destination),
					filePath: destination.path, // Set the file path
					fileSize: fileSize
				)

				let context = modelContainer.mainContext
				context.insert(downloadedEpisodeModel)
				try context.save()

				let downloadedState = DownloadState.downloaded(localURL: destination)
				self.currentDownloads[episode.id] = downloadedState
				completion(.success(downloadedState))
			} catch {
				let failedState = DownloadState.failed(error: error.localizedDescription)
				self.currentDownloads[episode.id] = failedState
				completion(.failure(error))
			}
		}
	}

	/// Downloads a file from a URL with progress reporting
	/// - Parameters:
	///   - url: The URL to download from
	///   - episodeId: Unique identifier for the episode
	///   - progressHandler: Closure that receives download progress updates
	/// - Returns: The local URL where the file is saved
	private func downloadFile(
		from url: URL, episodeId: String,
		progressHandler: @escaping (Double) -> Void
	) async throws -> URL {
		let (bytes, response) = try await URLSession.shared.bytes(from: url)
		let expectedContentLength = Int64(response.expectedContentLength)

		// Create a unique local file URL
		let documentsPath = FileManager.default.urls(
			for: .applicationSupportDirectory,
			in: .userDomainMask
		)[0]
		let directoryPath = documentsPath.appendingPathComponent(
			"NoctourneDownloads", isDirectory: true
		)

		// Create directory if it doesn't exist
		if !FileManager.default.fileExists(atPath: directoryPath.path) {
			try FileManager.default.createDirectory(
				at: directoryPath, withIntermediateDirectories: true
			)
		}

		let destinationUrl =
			directoryPath
				.appendingPathComponent("\(episodeId).mp3")

		// Delete existing file if it exists
		if FileManager.default.fileExists(atPath: destinationUrl.path) {
			try FileManager.default.removeItem(at: destinationUrl)
		}

		// Create empty file
		FileManager.default.createFile(
			atPath: destinationUrl.path,
			contents: nil
		)

		// Write data to file with progress reporting
		let fileHandle = try FileHandle(forWritingTo: destinationUrl)
		defer { try? fileHandle.close() }

		var downloadedBytes: Int64 = 0

		for try await byte in bytes {
			let data = Data([byte])
			try fileHandle.write(contentsOf: data)
			downloadedBytes += 1

			let progress =
				expectedContentLength > 0
					? Double(downloadedBytes) / Double(expectedContentLength) : 0
			progressHandler(progress)
		}

		return destinationUrl
	}

	/// Cancels an episode download
	/// - Parameter episodeId: The ID of the episode to cancel
	public func cancelDownload(episodeId: String) {
		downloadTasks[episodeId]?.cancel()
		downloadTasks.removeValue(forKey: episodeId)
		downloadProgressPublishers.removeValue(forKey: episodeId)
		currentDownloads.removeValue(forKey: episodeId)
	}

	/// Deletes a downloaded episode
	/// - Parameter episodeId: The ID of the episode to delete
	public func deleteDownloadedEpisode(episodeId: String) throws {
		// Find downloaded episode in SwiftData
		let context = modelContainer.mainContext
		let descriptor = FetchDescriptor<EpisodeModel>(
			predicate: #Predicate<EpisodeModel> { episode in
				episode.id == episodeId
			}
		)

		if let downloadedEpisode = try context.fetch(descriptor).first {
			// Delete the file
			let filePath = downloadedEpisode.filePath

			if let path = filePath {
				if FileManager.default.fileExists(atPath: path) {
					try FileManager.default.removeItem(at: URL(filePath: path))
				}
			}

			// Remove from SwiftData
			context.delete(downloadedEpisode)
			try context.save()

			// Update download state
			currentDownloads[episodeId] = .notDownloaded
		}
	}

	/// Checks if an episode is downloaded
	/// - Parameter episodeId: The ID of the episode to check
	/// - Returns: The download state of the episode
	public func getDownloadState(for episodeId: String) throws
		-> DownloadState
	{
		// First check if it's in the current downloads dictionary
		if let state = currentDownloads[episodeId] {
			return state
		}

		// Then check in SwiftData
		let context = modelContainer.mainContext
		let descriptor = FetchDescriptor<EpisodeModel>(
			predicate: #Predicate<EpisodeModel> { episode in
				episode.id == episodeId
			}
		)

		if let downloadedEpisode = try context.fetch(descriptor).first {
			let filePath = downloadedEpisode.filePath
			if let path = filePath {
				if FileManager.default.fileExists(atPath: path) {
					let localUrl = URL(fileURLWithPath: path)
					currentDownloads[episodeId] = .downloaded(localURL: localUrl)
					return .downloaded(localURL: localUrl)
				} else {
					// File is missing but entry exists in DB
					context.delete(downloadedEpisode)
					try context.save()
				}
			}
		}

		currentDownloads[episodeId] = .notDownloaded
		return .notDownloaded
	}

	/// Returns all downloaded episodes
	/// - Returns: An array of downloaded episodes
	public func getAllDownloadedEpisodes() throws -> [EpisodeModel] {
		let context = modelContainer.mainContext
		let descriptor = FetchDescriptor<EpisodeModel>(sortBy: [
			SortDescriptor(\.pubDate, order: .reverse),
		])
		return try context.fetch(descriptor)
	}

	/// Updates podcast subscription status
	/// - Parameters:
	///   - podcastModel: The podcast model to update
	///   - subscribe: Whether to subscribe (true) or unsubscribe (false)
	/// - Returns: True if successfully updated
	@discardableResult
	public func updateSubscription(_ podcastModel: PodcastModel, subscribe: Bool) throws -> Bool {
		let context = modelContainer.mainContext
		let showId = podcastModel.showID

		let descriptor = FetchDescriptor<PodcastModel>(
			predicate: #Predicate<PodcastModel> { show in
				show.showID == showId
			}
		)

		let existingPodcast = try context.fetch(descriptor).first

		if subscribe {
			if let existing = existingPodcast {
				// Update directly if it's the same instance
				if existing.id == podcastModel.id {
					podcastModel.isSubscribed = true
				} else {
					existing.isSubscribed = true
				}
				try context.save()

				if existing.automaticallyDownload || podcastModel.automaticallyDownload {
					Task {
						await checkAndDownloadNewEpisodesIfNeeded(for: showId)
					}
				}

				return true
			} else {
				let newPodcast = PodcastModel(
					showID: podcastModel.showID,
					showName: podcastModel.showName,
					artistName: podcastModel.artistName,
					feedURL: podcastModel.feedURL,
					artworkURL: podcastModel.artworkURL,
					automaticallyDownload: false,
					isSubscribed: true,
					genres: podcastModel.genres,
					trackCount: podcastModel.trackCount
				)
				context.insert(newPodcast)
				try context.save()

				return true
			}
		} else {
			if let existing = existingPodcast {
				if existing.id == podcastModel.id {
					podcastModel.isSubscribed = false
				} else {
					existing.isSubscribed = false
				}

				try context.save()

				// Defer deletion to allow UI to animate change
				DispatchQueue.main.async {
					context.delete(existing)
					try? context.save()
				}

				return true
			}

			return false
		}
	}

	/// Subscribes to a podcast from a PodcastResponse
	/// - Parameter response: The podcast response from iTunes API
	/// - Returns: True if successfully subscribed
	@discardableResult
	public func subscribeToPodcastResponse(_ response: PodcastResponse) throws -> Bool {
		let podcast = response.toPodcastModel()
		return try updateSubscription(podcast, subscribe: true)
	}

	/// Returns all subscribed podcasts
	/// - Returns: An array of podcast subscriptions
	public func getAllSubscriptions() throws -> [PodcastModel] {
		let context = modelContainer.mainContext
		let descriptor = FetchDescriptor<PodcastModel>(
			predicate: #Predicate<PodcastModel> { show in
				show.isSubscribed
			},
			sortBy: [SortDescriptor(\.showName)]
		)
		return try context.fetch(descriptor)
	}

	/// Checks if a podcast is subscribed
	/// - Parameter showId: The ID of the podcast to check
	/// - Returns: True if subscribed
	public func isSubscribed(showId: Int) throws -> Bool {
		let context = modelContainer.mainContext
		let descriptor = FetchDescriptor<PodcastModel>(
			predicate: #Predicate<PodcastModel> { show in
				show.showID == showId && show.isSubscribed
			}
		)
		return try !context.fetch(descriptor).isEmpty
	}

	/// Sets auto-download setting for a podcast subscription
	/// - Parameters:
	///   - showId: The ID of the podcast
	///   - autoDownload: Whether to enable auto-download
	/// - Returns: True if successful
	@discardableResult
	public func setAutoDownload(
		for showId: Int,
		autoDownload: Bool
	) throws -> Bool {
		let context = modelContainer.mainContext
		let descriptor = FetchDescriptor<PodcastModel>(
			predicate: #Predicate<PodcastModel> { show in
				show.showID == showId
			}
		)

		if let subscription = try context.fetch(descriptor).first {
			subscription.automaticallyDownload = autoDownload
			try context.save()
			return true
		}

		return false
	}

	/// Checks for new episodes for all subscribed podcasts and downloads them
	/// if auto-download is enabled
	/// - Returns: True if successful
	public func refreshAllPodcasts() async -> Bool {
		do {
			let subscriptions = try getAllSubscriptions()

			for subscription in subscriptions {
				if subscription.automaticallyDownload {
					await checkAndDownloadNewEpisodesIfNeeded(
						for: subscription.showID
					)
				}
			}
		} catch {
			return false
		}

		return true
	}

	/// Checks for new episodes for a specific podcast and downloads them if
	/// auto-download is enabled
	/// - Parameter showId: The ID of the podcast to check
	private func checkAndDownloadNewEpisodesIfNeeded(for showId: Int) async {
		do {
			let context = modelContainer.mainContext
			let descriptor = FetchDescriptor<PodcastModel>(
				predicate: #Predicate<PodcastModel> { show in
					show.showID == showId
				}
			)

			guard let subscription = try context.fetch(descriptor).first,
			      subscription.automaticallyDownload,
			      let feedUrl = URL(string: subscription.feedURL)
			else {
				return
			}

			// Get existing downloaded episodes for this podcast
			let downloadedDescriptor = FetchDescriptor<EpisodeModel>(
				predicate: #Predicate<EpisodeModel> { episode in
					episode.podcastId == showId
				}
			)
			let existingDownloads = try context.fetch(downloadedDescriptor)
			let existingIds = Set(existingDownloads.map(\.id))

			// Get latest episodes
			if let feedItems = try? await fetchEpisodes(from: feedUrl) {
				let episodes = convertToEpisodes(
					items: feedItems,
					podcastName: subscription.showName,
					podcastId: showId
				)

				// Download the last 3 episodes that aren't already downloaded
				let episodesToDownload = episodes.prefix(10)
					.filter { !existingIds.contains($0.id) }
				for episode in episodesToDownload.prefix(3) {
					downloadEpisode(
						episode,
						progressHandler: { _ in
						},
						completion: { _ in
						}
					)
				}
			}
		} catch {
			print("Error checking for new episodes: \(error)")
		}
	}

	/// Bookmarks an episode at a specific timestamp
	/// - Parameters:
	///   - episode: The episode to bookmark
	///   - timestamp: The position in seconds to bookmark
	///   - notes: Optional notes for the bookmark
	/// - Returns: True if successfully bookmarked
	@discardableResult
	public func bookmarkEpisode(
		_ episode: Episode, at timestamp: TimeInterval, notes _: String? = nil
	)
		throws -> Bool
	{
		let context = modelContainer.mainContext
		let episodeId = episode.id

		// First check if we already have this episode in SwiftData
		let descriptor = FetchDescriptor<EpisodeModel>(
			predicate: #Predicate<EpisodeModel> { model in
				model.id == episodeId
			}
		)

		let existingEpisodes = try context.fetch(descriptor)
		let episodeModel: EpisodeModel

		if let existingEpisode = existingEpisodes.first {
			// Use existing episode
			episodeModel = existingEpisode
		} else {
			// Create a new episode model
			episodeModel = EpisodeModel(
				title: episode.title,
				desc: episode.desc,
				pubDate: episode.pubDate,
				duration: episode.duration,
				audioURL: episode.audioURL,
				imageURL: episode.imageURL,
				podcastName: episode.podcastName,
				podcastId: episode.podcastId,
				bookmarked: true,
				progressListenedTo: timestamp,
				downloadState: episode.downloadState,
				fileSize: nil
			)
			context.insert(episodeModel)
		}

		// Update the episode model to be bookmarked
		episodeModel.bookmarked = true
		episodeModel.progressListenedTo = timestamp

		try context.save()
		return true
	}

	/// Removes a bookmark by resetting the bookmarked state of an episode
	/// - Parameter episodeId: The ID of the episode to unbookmark
	/// - Returns: True if successfully removed
	@discardableResult
	public func removeBookmark(episodeId: String) throws -> Bool {
		let context = modelContainer.mainContext
		let descriptor = FetchDescriptor<EpisodeModel>(
			predicate: #Predicate<EpisodeModel> { episode in
				episode.id == episodeId && episode.bookmarked
			}
		)

		if let bookmarkedEpisode = try context.fetch(descriptor).first {
			bookmarkedEpisode.bookmarked = false
			try context.save()
			return true
		}

		return false // No bookmarked episode found
	}

	/// Gets bookmarked episode by ID
	/// - Parameter episodeId: The ID of the episode
	/// - Returns: The bookmarked episode if found
	public func getBookmarkedEpisode(episodeId: String) throws -> EpisodeModel? {
		let context = modelContainer.mainContext
		let descriptor = FetchDescriptor<EpisodeModel>(
			predicate: #Predicate<EpisodeModel> { episode in
				episode.id == episodeId && episode.bookmarked
			}
		)

		return try context.fetch(descriptor).first
	}

	/// Gets all bookmarked episodes
	/// - Returns: Array of all bookmarked episodes
	public func getAllBookmarkedEpisodes() throws -> [EpisodeModel] {
		let context = modelContainer.mainContext
		let descriptor = FetchDescriptor<EpisodeModel>(
			predicate: #Predicate<EpisodeModel> { episode in
				episode.bookmarked
			},
			sortBy: [SortDescriptor(\.pubDate, order: .reverse)]
		)

		return try context.fetch(descriptor)
	}

	/// Gets all bookmarked episodes for UI compatibility
	/// - Returns: Array of all bookmarked episodes
	public func getAllBookmarks() throws -> [EpisodeModel] {
		// We're using the existing getAllBookmarkedEpisodes function to maintain consistency
		try getAllBookmarkedEpisodes()
	}

	/// Calculates the total storage used by downloaded episodes
	/// - Returns: The total storage in bytes
	public func calculateTotalStorage() throws -> Int64 {
		let episodes = try getAllDownloadedEpisodes()
		return episodes.reduce(0) { $0 + ($1.fileSize ?? 0) }
	}
}
