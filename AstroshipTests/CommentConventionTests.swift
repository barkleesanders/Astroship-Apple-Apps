//  CommentConventionTests.swift
//
//  SOFT-026: /// comments for public functions, /* */ comments for structs and classes, and // comments for the header
//  at the top of a file and everywhere else (D-11 defines "public function" as any function not marked private or
//  fileprivate). The checker below reads the real source files of the app target, so a new file or function that
//  breaks the convention fails the build's tests. The checker itself is tested on small samples, both ways.

import XCTest

/// One rule break found in a source file.
struct CommentViolation: Equatable, CustomStringConvertible {
    let line: Int
    let message: String
    var description: String { "line \(line): \(message)" }
}

/// Reads Swift source text and reports where it breaks the SOFT-026 comment convention.
enum CommentConvention {
    private static let modifierWords = "public|internal|private|fileprivate|final|nonisolated|open|indirect|static|class|override|mutating|convenience|required"

    private static func matches(_ pattern: String, _ text: String) -> NSTextCheckingResult? {
        try! NSRegularExpression(pattern: pattern).firstMatch(in: text, range: NSRange(text.startIndex..., in: text))
    }

    private enum Kind { case type, ext, funcPublic, funcPrivate, other }

    private static func classify(_ line: String) -> Kind {
        let attrs = #"(?:@\w+(?:\([^)]*\))?\s+)*"#
        if matches(#"^\s*"# + attrs + #"(?:(?:public|internal|private|fileprivate|final|nonisolated|open|indirect)\s+)*(struct|class|enum|protocol|actor)\s+\w+"#, line) != nil { return .type }
        if matches(#"^\s*"# + attrs + #"(?:(?:public|internal|private|fileprivate|nonisolated)\s+)*extension\s+"#, line) != nil { return .ext }
        if let m = matches(#"^\s*"# + attrs + #"((?:(?:"# + modifierWords + #")(?:\([^)]*\))?\s+)*)func\s+"#, line) {
            let mods = (line as NSString).substring(with: m.range(at: 1))
            return mods.range(of: #"\b(private|fileprivate)\b"#, options: .regularExpression) != nil ? .funcPrivate : .funcPublic
        }
        return .other
    }

    /// The line without string literals and trailing // comments, for counting braces.
    private static func code(_ line: String) -> String {
        var out = "", inString = false
        let chars = Array(line)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if inString {
                if c == "\\" { i += 2; continue }
                if c == "\"" { inString = false }
            } else if c == "\"" {
                inString = true
            } else if c == "/", i + 1 < chars.count, chars[i + 1] == "/" {
                break
            } else {
                out.append(c)
            }
            i += 1
        }
        return out
    }

    private enum BlockKind { case triple, star, plain }
    private struct Block { let start: Int; let end: Int; let kind: BlockKind }
    private struct Decl { let index: Int; let kind: Kind; let context: String }

    private static func isAttributeOnly(_ line: String) -> Bool {
        matches(#"^\s*@\w+(\([^)]*\))?\s*$"#, line) != nil
    }

    /// Every rule break in `source`.
    static func violations(in source: String) -> [CommentViolation] {
        let lines = source.components(separatedBy: "\n")
        var result: [CommentViolation] = []

        if let first = lines.first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }),
           let line = lines.firstIndex(of: first) {
            let t = first.trimmingCharacters(in: .whitespaces)
            if !t.hasPrefix("//") || t.hasPrefix("///") {
                result.append(.init(line: line + 1, message: "file must start with a // header comment"))
            }
        }

        var blocks: [Block] = []
        var decls: [Decl] = []
        var stack: [String] = []
        var pending: String?
        var inBlock = false
        var blockStart = 0
        var i = 0
        while i < lines.count {
            let line = lines[i]
            let s = line.trimmingCharacters(in: .whitespaces)
            if inBlock {
                if s.contains("*/") { inBlock = false; blocks.append(.init(start: blockStart, end: i, kind: .star)) }
                i += 1; continue
            }
            if s.hasPrefix("/*") {
                let isStar = s.hasPrefix("/**")
                if let close = s.range(of: "*/"), s.distance(from: s.startIndex, to: close.lowerBound) > 1 {
                    blocks.append(.init(start: i, end: i, kind: isStar ? .star : .plain))
                } else {
                    inBlock = true; blockStart = i
                }
                i += 1; continue
            }
            if s.hasPrefix("///") {
                var j = i
                while j < lines.count, lines[j].trimmingCharacters(in: .whitespaces).hasPrefix("///") { j += 1 }
                blocks.append(.init(start: i, end: j - 1, kind: .triple))
                i = j; continue
            }
            let stripped = code(line)
            let kind = classify(line)
            if kind != .other { decls.append(.init(index: i, kind: kind, context: stack.last ?? "top")) }
            if kind == .type || kind == .ext { pending = "type" } else if kind == .funcPublic || kind == .funcPrivate { pending = "code" }
            for ch in stripped {
                if ch == "{" { stack.append(pending ?? "code"); pending = nil } else if ch == "}" { _ = stack.popLast() }
            }
            if pending != nil, stripped.contains(";"), !stripped.contains("{") { pending = nil }
            i += 1
        }

        let blockEndingAt = Dictionary(blocks.map { ($0.end, $0) }, uniquingKeysWith: { a, _ in a })
        let declAt = Dictionary(decls.map { ($0.index, $0) }, uniquingKeysWith: { a, _ in a })

        func blockAbove(_ index: Int) -> Block? {
            var j = index - 1
            while j >= 0, isAttributeOnly(lines[j]) { j -= 1 }
            return blockEndingAt[j]
        }
        for d in decls {
            let above = blockAbove(d.index)
            if d.kind == .funcPublic, d.context == "top" || d.context == "type", above?.kind != .triple {
                result.append(.init(line: d.index + 1, message: "non-private func needs a /// comment"))
            }
            if d.kind == .type, d.context == "top", above?.kind != .star {
                result.append(.init(line: d.index + 1, message: "top-level type needs a /** */ comment"))
            }
        }
        for b in blocks {
            var j = b.end + 1
            while j < lines.count, isAttributeOnly(lines[j]) { j += 1 }
            let d = declAt[j]
            switch b.kind {
            case .triple:
                if !(d?.kind == .funcPublic && (d?.context == "top" || d?.context == "type")) {
                    result.append(.init(line: b.start + 1, message: "/// is only for non-private functions"))
                }
            case .star:
                if d?.kind != .type { result.append(.init(line: b.start + 1, message: "/** */ is only for types")) }
            case .plain:
                result.append(.init(line: b.start + 1, message: "use // not /* */"))
            }
        }
        return result.sorted { $0.line < $1.line }
    }
}

final class CommentConventionTests: XCTestCase {

    /// The app target's folder, found from this file's own path.
    private var sourceRoot: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Astroship-Apple-Apps")
    }

    func testEverySourceFileOfTheAppFollowsTheConvention() throws {
        let files = try XCTUnwrap(FileManager.default.enumerator(at: sourceRoot, includingPropertiesForKeys: nil))
            .compactMap { $0 as? URL }
            .filter { $0.pathExtension == "swift" }
        XCTAssertGreaterThan(files.count, 30, "the source tree was not found at \(sourceRoot.path)")
        var problems: [String] = []
        for file in files {
            let source = try String(contentsOf: file, encoding: .utf8)
            for violation in CommentConvention.violations(in: source) {
                problems.append("\(file.lastPathComponent) \(violation)")
            }
        }
        XCTAssertEqual(problems, [], "SOFT-026 violations:\n" + problems.joined(separator: "\n"))
    }

    // MARK: - The checker catches what it should

    func testAGoodFilePasses() {
        let source = """
        //  Good.swift
        //  header

        /** A thing. */
        struct Thing {
            // Not a doc comment: properties use //.
            var value = 1

            /// Does the thing.
            func run() {
                // inside a body, // comments only
                let x = 1
            }

            // A private helper uses // too.
            private func help() {}
        }
        """
        XCTAssertEqual(CommentConvention.violations(in: source), [])
    }

    func testEachRuleBreakIsReported() {
        let source = """
        import Foundation

        /// A type with the wrong comment style.
        struct Thing {
            /// A property with a doc comment.
            var value = 1

            func undocumented() {}

            /// A private function with a doc comment.
            private func help() {
                /// a doc comment inside a body
                let x = 1
            }

            /* plain block */
            var other = 2
        }

        class Bare {}
        """
        let messages = Set(CommentConvention.violations(in: source).map(\.message))
        XCTAssertEqual(messages, [
            "file must start with a // header comment",
            "/// is only for non-private functions",
            "top-level type needs a /** */ comment",
            "non-private func needs a /// comment",
            "use // not /* */",
        ])
    }

    func testBracesInStringsDoNotConfuseTheNesting() {
        let source = """
        // header

        /** Type. */
        struct Thing {
            /// Prints.
            func run() {
                let s = "{ not a brace"
                func local() {}
            }
        }
        """
        XCTAssertEqual(CommentConvention.violations(in: source), [], "a local func inside a body needs no doc comment")
    }
}
