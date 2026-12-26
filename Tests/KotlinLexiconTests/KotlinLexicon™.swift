@_exported import Hope
@_exported import Lexicon
@_exported import KotlinLexicon
import UniformTypeIdentifiers

final class KotlinLexicon™: Hopes {
	
	/// The `Resources/*.kt` files are also compiled and tested by the Kotlin runtime in `Kotlin/`.
	func test_generator() async throws {
		for name in ["test", "object"] {
			var json = try await name.taskpaper().lexicon().json()
			json.date = Date(timeIntervalSinceReferenceDate: 0)
			
			let code = try Generator.generate(json).string()
			
			try hope(code) == "\(name).kt".file().string()
		}
	}
	
	/// A synonym of a child inherited through types that share their own types, layer upon layer: every path
	/// through the layers leads to the same few classes, and there are 2^40 paths.
	func test_synonym_of_a_child_inherited_through_many_paths() async throws {
		let layers = 40
		var lines = ["r:", "\tt:"]
		for i in 0..<layers {
			for c in ["a", "b"] {
				lines += ["\t\t\(c)\(i):"]
				if i < layers - 1 { lines += ["\t\t+ r.t.a\(i + 1)", "\t\t+ r.t.b\(i + 1)"] }
			}
		}
		lines += ["\t\tz:", "\t\t\tleaf:", "\tx:", "\t+ r.t.a0", "\t+ r.t.z", "\t\tsyn:", "\t\t= leaf"]
		
		let json = try await lines.joined(separator: "\n").lexicon().json()
		let code = try Generator.generate(json).string()
		
		try hope(code.contains("public typealias L_r_x_syn = L_r_t_z_leaf\n")) == true
	}
	
	/// Large lexicons are generated as several files, because one Kotlin file compiles to one JVM class, and that
	/// can only be so big. Together the files declare exactly what the one file does.
	func test_files() async throws {
		let json = try await "test".taskpaper().lexicon().json()
		let whole = try Generator.generate(json).string()
		
		let one = try Generator.files(json).map{ try $0.string() }
		try hope(one) == [whole]
		
		let files = try Generator.files(json, linesPerFile: 10).map{ try $0.string() }
		try hope(files.count) == 6
		
		let header = try whole.range(of: "import lexicon.* // https://github.com/thousandyears/Lexicon\n\n").try().upperBound
		for file in files {
			try hope(file.hasPrefix(whole[..<header])) == true
			try hope(file.split(separator: "\n").count) <= 3 + 1 + 10
		}
		try hope(files.map{ $0[header...] }.joined()) == String(whole[header...])
	}
	
	/// Writing a lexicon large enough for two files, where an earlier run left more: the numbered files it
	/// generated go, even past a gap, and no other file does.
	func test_write() async throws {
		let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
		try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
		defer { try? FileManager.default.removeItem(at: directory) }
		
		func file(_ name: String) -> URL { directory.appendingPathComponent(name) }
		func names() throws -> [String] { try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted() }
		let generated = try Generator.fileHeader.try() + "// from an earlier run\n"
		let other = "// not generated\n"
		
		let kept = ["big.3.kt", "big.01.kt", "big.x.kt", "big.2.swift", "big.2.json", "big.2.txt", "bigger.2.kt", "other.kt"]
		for name in kept { try Data(other.utf8).write(to: file(name)) }
		for name in ["big.1.kt", "big.2.kt", "big.4.kt", "big.10.kt"] { try Data(generated.utf8).write(to: file(name)) }
		try Data(generated.utf8).write(to: file("big.2.txt"))
		
		let json = try await (["big:"] + (0..<600).map{ "\tn\($0):" }).joined(separator: "\n").lexicon().json()
		let files = try Generator.files(json)
		try hope(files.count) == 2
		
		var (written, removed) = try Generator.write(json, to: file("big"))
		try hope(written.map(\.lastPathComponent)) == ["big.kt", "big.1.kt"]
		try hope(removed.map(\.lastPathComponent)) == ["big.2.kt", "big.4.kt", "big.10.kt"]
		try hope(names()) == (kept + ["big.kt", "big.1.kt"]).sorted()
		try hope(Data(contentsOf: file("big.kt"))) == files[0]
		try hope(Data(contentsOf: file("big.1.kt"))) == files[1]
		try hope(String(contentsOf: file("big.3.kt"))) == other
		
		// A generator of one file writes it, and removes nothing, whatever the numbered files beside it hold.
		(written, removed) = try OneFile.write(json, to: file("big"))
		try hope(written.map(\.lastPathComponent)) == ["big.txt"]
		try hope(removed) == []
		try hope(names()) == (kept + ["big.kt", "big.1.kt", "big.txt"]).sorted()
		
		// The lexicon small again: one file, and the second of the last run goes.
		let small = try await "test".taskpaper().lexicon().json()
		(written, removed) = try Generator.write(small, to: file("big"))
		try hope(written.map(\.lastPathComponent)) == ["big.kt"]
		try hope(removed.map(\.lastPathComponent)) == ["big.1.kt"]
		try hope(names()) == (kept + ["big.kt", "big.txt"]).sorted()
	}
}

private enum OneFile: CodeGenerator {
	static let utType = UTType.plainText
	static let command = "one-file"
	static func generate(_ json: Lexicon.Graph.JSON) throws -> Data { Data(json.name.utf8) }
}
