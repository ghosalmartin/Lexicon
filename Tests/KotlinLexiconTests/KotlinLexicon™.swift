@_exported import Hope
@_exported import Lexicon
@_exported import KotlinLexicon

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
}
