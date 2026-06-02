//
//  FileStorage.swift
//  AIAdvent
//
//  Created by Сергей Лепинин on 07/12/2024.
//  Copyright © 2024 Sergio Lechini. All rights reserved.
//

import Foundation

public final class FileStorage {
	public enum Constants {
		public static let bookDir = "books"
	}

	public let documentsFolder: URL

	private let fileManager = FileManager.default

	public init() {
		let temporaryDirectory = fileManager.temporaryDirectory

		self.documentsFolder = fileManager.urls(
			for: .documentDirectory,
			in: .userDomainMask
		).first ?? temporaryDirectory
	}

	public func storageURL(for folder: FileStorageFolder) -> URL {
		let url = documentsFolder.appendingPathComponent(folder.name)

		if !fileManager.fileExists(atPath: url.relativePath) {
			try? fileManager.createDirectory(
				atPath: url.relativePath,
				withIntermediateDirectories: true
			)
		} 

		return url
	}

	public func bookFolder(for fileName: String) -> URL? {
		documentsFolder.appending(
			path: FileStorage.Constants.bookDir
		).appending(path: fileName)
	}

	public func isExist(url: URL) -> Bool {
		fileManager.fileExists(atPath: url.relativePath)
	}

	public func tryDownloadUbiquitous(at url: URL) {
		var isUbiquitous = false
		if (try? url.resourceValues(forKeys: [.isUbiquitousItemKey]))?.isUbiquitousItem == true {
			isUbiquitous = true
		}

		if isUbiquitous {
			try? FileManager.default.startDownloadingUbiquitousItem(at: url)
		}
	}

	public func replaceURLPrefix(
		from: FileURLPrefixes,
		to: FileURLPrefixes,
		in url: URL
	) -> URL? {
		guard url.absoluteString.hasPrefix(from.prefix) else {
			return nil
		}

		let stringURL = url.absoluteString.replacingOccurrences(
			of:from.prefix,
			with: to.prefix
		)

		return URL(string: stringURL)
	}

	public func prepareFileName(_ fileName: String, maxLength: Int = 100) -> String {
		let replacers: [String] = [
			"•", "$", "'", "‘", "’", "?", "+", "#", "...", "(", ")", "«", "»",
			"\"", "[", "]", "/", "&", "!", "~", ">", "<", "*", ";", "\\"
		]

		let replacersUnderscore: [String] = [
			"\u{00a0}", "\u{2014}", "\u{3000}", "–", "-", ",", " ", ":", "__", ".", "\n"
		]

		let invalidNames = ["aspose", "unknown", "untitled", "upload"]

		let invalidCharacterSet = CharacterSet(charactersIn: "/\\:?%*|\"<>")
			.union(.controlCharacters)
			.union(.whitespaces)

		var name = fileName.lowercased()

		for r in replacers {
			name = name.replacingOccurrences(of: r, with: "")
		}

		for r in replacersUnderscore {
			name = name.replacingOccurrences(of: r, with: "_")
		}

		name = String(name.unicodeScalars.filter { !invalidCharacterSet.contains($0) })
			.replacingOccurrences(of: "'", with: "")
			.trimmingCharacters(in: .whitespacesAndNewlines)

		name = String(name.prefix(maxLength))

		if invalidNames.contains(name) || name.isEmpty {
			return String(Int(Date().timeIntervalSince1970))
		}

		return name
	}

	public func createFolder(named folderName: String, in directory: URL) throws -> URL {
		let folderURL = directory.appendingPathComponent(folderName)

		if !fileManager.fileExists(atPath: folderURL.path) {
			try fileManager.createDirectory(at: folderURL, withIntermediateDirectories: true)
		}

		return folderURL
	}

	public func copy(from: URL, to: URL) throws {
		guard from != to else {
			return
		}
		try delete(from: to)
		try fileManager.copyItem(at: from, to: to)
	}

	public func delete(from: URL) throws {
		if fileManager.fileExists(atPath: from.path) {
			try fileManager.removeItem(at: from)
		}
	}
}
