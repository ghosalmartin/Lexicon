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
}

public extension CodeGenerator {
	
	static func files(_ json: Lexicon.Graph.JSON) throws -> [Data] {
		[try generate(json)]
	}
}
