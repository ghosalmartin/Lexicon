//
// github.com/screensailor 2022
//

import Lexicon
import UniformTypeIdentifiers

public enum Generator: CodeGenerator {
	
	public static let utType = UTType(filenameExtension: "kt", conformingTo: .sourceCode)!
	public static let command = "kotlin-lexicon"
	
	/// The start of every generated file.
	public static let fileHeader: String? = """
	@file:Suppress("ClassName", "ObjectPropertyName", "RemoveRedundantBackticks")
	
	import kotlin.jvm.JvmName
	import lexicon.* // https://github.com/thousandyears/Lexicon
	
	
	"""
	
	/// The most declarations a file of `files` holds. The top-level properties of a Kotlin file compile to one JVM
	/// class, which has room for a few thousand of them: a lexicon of some 3,000 lemmas in one file is "too large".
	public static let linesPerFile = 2000
	
	/// The whole lexicon as one file. Past a few thousand lemmas it does not compile for the JVM: use `files`.
	public static func generate(_ json: Lexicon.Graph.JSON) throws -> Data {
		Data(json.kotlin(linesPerFile: .max).joined().utf8)
	}
	
	/// The lexicon as files of at most `linesPerFile` declarations each, declaring together what `generate` does.
	public static func files(_ json: Lexicon.Graph.JSON) throws -> [Data] {
		try files(json, linesPerFile: linesPerFile)
	}
	
	public static func files(_ json: Lexicon.Graph.JSON, linesPerFile: Int) throws -> [Data] {
		json.kotlin(linesPerFile: linesPerFile).map{ Data($0.utf8) }
	}
}

private extension Lexicon.Graph.JSON {
	
	func kotlin(linesPerFile: Int) -> [String] {
		
		// Built once: it indexes every class.
		let resolve = resolver()
		
		let header = Generator.fileHeader ?? ""
		
		let root = """
		public val `\(name)`: L_\(name) = L_\(name)("\(name)")
		
		
		"""
		
		// Every line is a declaration of its own, so a file can end after any of them.
		let lines = classes.flatMap{ $0.kotlin(prefix: ("L", "I"), resolve: resolve) }
		let size = max(1, linesPerFile)
		let files = stride(from: 0, to: max(1, lines.count), by: size).map{ start in
			lines[start..<min(start + size, lines.count)].joined(separator: "\n") + "\n"
		}
		
		return files.enumerated().map{ i, file in header + (i == 0 ? root : "") + file }
	}
}

private extension Lexicon.Graph.JSON {
	
	/// The class a protonym names. A synonym's protonym can run through children its class inherits,
	/// such as `one.good` where `good` comes from a type of `one`; there is no class with that id,
	/// so follow the types to the class that declares it.
	func resolver() -> (Lemma.ID) -> Lemma.ID {
		let byID = Dictionary(classes.map{ ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
		// What `member` found, so that types reached along many paths are searched once, not once per path.
		var members: [String: Lemma.ID?] = [:]
		// The searches under way, to stop at a cycle, and how many searches were cut short. What a search finds, or
		// fails to, with a cut beneath it is not remembered: it depends on where the search began, and another
		// beginning elsewhere on the cycle may find something else.
		var searching: Set<String> = []
		var cuts = 0
		func resolve(_ id: Lemma.ID, _ depth: Int) -> Lemma.ID? {
			guard depth < 64 else { cuts += 1; return nil }
			if let klass = byID[id] {
				return klass.protonym.flatMap{ resolve($0, depth + 1) } ?? id
			}
			guard let dot = id.lastIndex(of: ".") else { return nil }
			guard let parent = resolve(String(id[..<dot]), depth + 1) else { return nil }
			return member(of: parent, named: String(id[id.index(after: dot)...]), depth + 1)
		}
		func member(of id: Lemma.ID, named name: String, _ depth: Int) -> Lemma.ID? {
			guard let klass = byID[id] else { return nil }
			let key = "\(id) \(name)"
			if let found = members[key] { return found }
			guard depth < 64, searching.insert(key).inserted else { cuts += 1; return nil }
			defer { searching.remove(key) }
			let before = cuts
			var found: Lemma.ID?
			if let o = byID["\(id).\(name)"] {
				found = o.protonym.flatMap{ resolve($0, depth + 1) } ?? o.id
			} else {
				for type in klass.type ?? [] {
					found = resolve(type, depth + 1).flatMap{ member(of: $0, named: name, depth + 1) }
					if found != nil { break }
				}
			}
			if cuts == before { members[key] = found }
			return found
		}
		return { resolve($0, 0) ?? $0 }
	}
}

private extension Lexicon.Graph.Node.Class.JSON {
	
	func kotlin(prefix: (class: String, protocol: String), resolve: (Lemma.ID) -> Lemma.ID) -> [String] {
		
		guard mixin == nil else {
			return []
		}
		
		var lines: [String] = []
		let T = id.idToClassSuffix
		let (L, I) = prefix
		
		if let protonym = protonym {
			lines += "public typealias \(L)_\(T) = \(L)_\(resolve(protonym).idToClassSuffix)"
			return lines
		}
		
		lines += "public class \(L)_\(T)(id: String) : L(id), \(I)_\(T)"
		
		let supertype = supertype?
			.replacingOccurrences(of: "_", with: "__")
			.replacingOccurrences(of: ".", with: "_")
			.replacingOccurrences(of: "__&__", with: ", I_")
		
		lines += "public interface \(I)_\(T) : \(I)\(supertype.map{ "_\($0)" } ?? "")"
		
		guard hasProperties else {
			return lines
		}
		
		for child in children ?? [] {
			let S = "\(id).\(child)".idToClassSuffix
			let C = "\(L)_\(S)"
			lines += "public val \(I)_\(T).`\(child)`: \(C) get() = \(C)(\"${`__`}.\(child)\")"
			lines += "@get:JvmName(\"K_\(S)\") public val K<\(I)_\(T)>.`\(child)`: K<\(C)> get() = K(`___`.`\(child)`, `____`)"
		}
		
		for (synonym, protonym) in (synonyms?.sortedByLocalizedStandard(by: \.key) ?? []) {
			let S = "\(id).\(synonym)".idToClassSuffix
			let C = "\(L)_\(S)"
			let P = protonym.split(separator: ".").map{ "`\($0)`" }.joined(separator: ".")
			lines += "public val \(I)_\(T).`\(synonym)`: \(C) get() = \(P)"
			lines += "@get:JvmName(\"K_\(S)\") public val K<\(I)_\(T)>.`\(synonym)`: K<\(C)> get() = \(P)"
		}
		
		return lines
	}
}

private extension String {
	
	var idToClassSuffix: String {
		replacingOccurrences(of: "_", with: "__")
			.replacingOccurrences(of: ".", with: "_")
			.replacingOccurrences(of: "_&_", with: "_")
	}
}
