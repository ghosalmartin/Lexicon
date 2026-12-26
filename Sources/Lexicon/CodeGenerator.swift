//
// github.com/screensailor 2022
//

import UniformTypeIdentifiers

public protocol CodeGenerator {
	static var utType: UTType { get }
	static var command: String { get }
	static func generate(_ json: Lexicon.Graph.JSON) throws -> Data
	/// The code as files, for a generator whose language limits how much one file can hold. The first is the main
	/// file, and the rest are to be saved beside it. By default the one file of `generate`.
	static func files(_ json: Lexicon.Graph.JSON) throws -> [Data]
	/// What every file of `files` starts with, for a generator that can write more than one: it tells the numbered
	/// files of an earlier run from anyone else's. By default nil, for a generator of one file.
	static var fileHeader: String? { get }
}

public extension CodeGenerator {
	
	static func files(_ json: Lexicon.Graph.JSON) throws -> [Data] {
		[try generate(json)]
	}
	
	static var fileHeader: String? { nil }
}

public extension CodeGenerator {
	
	/// Writes the files of `files`: the first at `base` with this generator's extension, any others numbered beside
	/// it, as `name.1.kt`.
	///
	/// A generator with a `fileHeader` also removes the numbered files an earlier run left that this one did not
	/// write, since they would declare everything a second time: those named `name.<n>.kt` that start with the
	/// header. Nothing else is removed, and a generator of one file removes nothing.
	@discardableResult
	static func write(_ json: Lexicon.Graph.JSON, to base: URL) throws -> (written: [URL], removed: [URL]) {
		guard let `extension` = utType.preferredFilenameExtension else {
			throw "\(command) does not have a valid uniform type identifier: \(utType)"
		}
		
		let files = try files(json)
		let written = files.indices.map{ i in
			(i == 0 ? base : base.appendingPathExtension("\(i)")).appendingPathExtension(`extension`)
		}
		for (file, data) in zip(written, files) {
			try data.write(to: file)
		}
		
		guard base.isFileURL, let header = fileHeader.map({ Data($0.utf8) }), !header.isEmpty else {
			return (written, [])
		}
		let directory = base.deletingLastPathComponent()
		let (prefix, suffix) = ("\(base.lastPathComponent).", ".\(`extension`)")
		var removed: [(Int, URL)] = []
		for name in try FileManager.default.contentsOfDirectory(atPath: directory.path) {
			guard name.hasPrefix(prefix), name.hasSuffix(suffix), name.count > prefix.count + suffix.count else {
				continue
			}
			let number = name.dropFirst(prefix.count).dropLast(suffix.count)
			guard let n = Int(number), "\(n)" == number, n >= files.count else {
				continue
			}
			let file = directory.appendingPathComponent(name)
			guard let handle = try? FileHandle(forReadingFrom: file) else {
				continue
			}
			let start = handle.readData(ofLength: header.count)
			try? handle.close()
			guard start == header else {
				continue
			}
			try FileManager.default.removeItem(at: file)
			removed.append((n, file))
		}
		return (written, removed.sorted{ $0.0 < $1.0 }.map(\.1))
	}
}
