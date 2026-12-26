import ArgumentParser
import Collections
import Foundation
import Lexicon
import LexiconGenerators

@main
struct CodeGeneratorCommand: AsyncParsableCommand {

	static var configuration = CommandConfiguration(
		commandName: "lexicon-generate",
		abstract: "A utility for generating code from lexicon documents.",
		version: "1.0.0"
	)

	@Argument(help: "File path or URL to the lexicon")
	var input: URL

	@Option(
		name: .shortAndLong,
		help: "Output path excluding extension, if not specified the same directory and name of the lexicon will be used"
	)
	var output: URL?

	@Option(
		name: .shortAndLong,
		help:
		"""
		Types of code to generate. Comma separated.

		Generators:
			\(Lexicon.Graph.JSON.generators.commandHelp)

		Example:
			--type swift,kotlin
		"""
	)
	var type: [String]

	@Flag(name: .shortAndLong)
	var quiet: Bool = false

	private var isLogging: Bool { !quiet }

	mutating func run() async throws {
		let name = String(input.lastPathComponent.split(separator: ".")[0])
		if isLogging {
			print("\(name) lexicon")
		}
		let lexicon = try await Lexicon.from(
			TaskPaper(Data(contentsOf: input)).decode()
		)
		let json = await lexicon.json()
		// Each generator's files: the first at the output path, any others numbered beside it, as `name.1.kt`.
		let code = try type.map { command -> (base: URL, extension: String, files: [Data]) in
			guard let generator = Lexicon.Graph.JSON.generators.find(command) else {
				fatalError("Unable to find a generator for \(command)")
			}
			guard let `extension` = generator.utType.preferredFilenameExtension else {
				fatalError("\(command) does not have a valid uniform type identifier: \(generator.utType)")
			}
			return (
				base: output ?? input.deletingLastPathComponent().appendingPathComponent(name),
				extension: `extension`,
				files: try generator.files(json)
			)
		}
		for (base, `extension`, files) in code {
			func file(_ i: Int) -> URL {
				(i == 0 ? base : base.appendingPathExtension("\(i)")).appendingPathExtension(`extension`)
			}
			for (i, data) in files.enumerated() {
				if isLogging { print(file(i).path) }
				try data.write(to: file(i))
			}
			// The numbered files of an earlier, larger lexicon would declare everything a second time.
			var stale = files.count
			while base.isFileURL, FileManager.default.fileExists(atPath: file(stale).path) {
				if isLogging { print("removed \(file(stale).path)") }
				try FileManager.default.removeItem(at: file(stale))
				stale += 1
			}
		}
	}
}

typealias Generators = OrderedDictionary<String, CodeGenerator.Type>

extension Generators {

	var commandHelp: String { values.map { $0.command }.joined(separator: ", ") }

	func find(_ command: String) -> CodeGenerator.Type? {
		first { _, value in value.command == command }?.value
	}
}

extension URL: ExpressibleByArgument {

	public init?(argument: String) {
		if argument.hasPrefix("http") {
			self.init(string: argument)
		} else {
			self.init(fileURLWithPath: argument)
		}
	}
}

extension Array: ExpressibleByArgument where Element: ExpressibleByArgument {

	public init?(argument: String) {
		self = argument.split(separator: ",").compactMap { substring in
			Element(argument: String(substring))
		}
	}
}
