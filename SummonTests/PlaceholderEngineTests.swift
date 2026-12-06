import XCTest
@testable import Summon

final class PlaceholderEngineTests: XCTestCase {

    private struct VectorFile: Decodable {
        struct FixedContext: Decodable {
            let dateIso: String
            let clipboard: String
            let activeApp: String
        }
        struct Vector: Decodable {
            let id: String
            let template: String
            let values: [String: String]
            let expectedInteractiveKeys: [String]
            let expectedControlKindByKey: [String: String]?
            let expectedRendered: String
        }
        let version: Int
        let fixedContext: FixedContext
        let vectors: [Vector]
    }

    func testGoldenCrossOSPlaceholderVectors() throws {
        let testFileURL = URL(fileURLWithPath: #filePath)
        let repoRoot = testFileURL.deletingLastPathComponent().deletingLastPathComponent()
        let vectorsURL = repoRoot.appendingPathComponent("shared/test-fixtures/placeholder-vectors.json")
        let data = try Data(contentsOf: vectorsURL)
        let fixture = try JSONDecoder().decode(VectorFile.self, from: data)

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let fixedDate = try XCTUnwrap(calendar.date(from: DateComponents(
            timeZone: TimeZone(secondsFromGMT: 0),
            year: 2026, month: 12, day: 4, hour: 18, minute: 15, second: 9
        )))
        let ctx = PlaceholderContext(
            now: fixedDate,
            calendar: calendar,
            clipboardText: fixture.fixedContext.clipboard,
            activeAppName: fixture.fixedContext.activeApp,
            shellDialect: .posix
        )

        for v in fixture.vectors {
            let doc = PlaceholderEngine.parse(v.template)
            XCTAssertEqual(
                doc.fields.map(\.canonicalKey),
                v.expectedInteractiveKeys,
                "Vector \(v.id) interactive keys mismatch"
            )
            if let expectedKinds = v.expectedControlKindByKey {
                for (key, expectedKind) in expectedKinds {
                    XCTAssertEqual(
                        doc.fieldsByKey[key]?.control.kindName,
                        expectedKind,
                        "Vector \(v.id) control kind mismatch for \(key)"
                    )
                }
            }
            let rendered = PlaceholderEngine.render(document: doc, values: v.values, context: ctx)
            XCTAssertEqual(rendered, v.expectedRendered, "Vector \(v.id) rendered output mismatch")
        }
    }

    func testFiftyKeyCapAndPresetLastUsedPrecedence() {
        let template = (1...60).map { "{{Key\($0)=d\($0)}}" }.joined(separator: " ")
        let doc = PlaceholderEngine.parse(template)
        XCTAssertEqual(doc.fields.count, PlaceholderEngine.maxInteractiveKeys)
        XCTAssertEqual(doc.fields.first?.canonicalKey, "key1")
        XCTAssertEqual(doc.fields.last?.canonicalKey, "key50")

        let ctx = PlaceholderContext(clipboardText: "CLIP", activeAppName: "Xcode")
        let vals = PlaceholderEngine.initialValues(
            for: doc,
            context: ctx,
            activePresetValues: ["key1": "from-preset"],
            lastUsedValues: ["key1": "from-last", "key2": "from-last"],
            useLastUsed: true
        )
        XCTAssertEqual(vals["key1"], "from-preset")
        XCTAssertEqual(vals["key2"], "from-last")
        XCTAssertEqual(vals["key3"], "d3")
    }

    /// `EXP-COMP-INLINE-PERF`: 4 KB prompt with 25 inline tags (including 5 duplicate `{{Client}}` occurrences)
    /// must re-render on each keystroke well under `< 2 ms` main-thread budget.
    func testExpCompInlinePerfLatencyUnder2ms() {
        var parts: [String] = []
        for i in 1...20 {
            parts.append("Section \(i): Please review {{Field\(i)=value\(i)}} for {{Client}} with careful detail. " + String(repeating: "Context text. ", count: 10))
        }
        parts.append("Summary for {{Client}}, {{Client}}, {{Client}}, {{Client}} and {{select: Tone | *Warm, Direct}}.")
        let template = parts.joined(separator: "\n")
        XCTAssertGreaterThan(template.utf8.count, 3500)

        let doc = PlaceholderEngine.parse(template)
        XCTAssertEqual(doc.fields.count, 22)

        let ctx = PlaceholderContext(clipboardText: "ENG-99", activeAppName: "Cursor")
        var values = PlaceholderEngine.initialValues(for: doc, context: ctx)

        // Warmup
        _ = PlaceholderEngine.render(document: doc, values: values, context: ctx)

        let iterations = 200
        let start = CFAbsoluteTimeGetCurrent()
        for step in 0..<iterations {
            values["client"] = "Acme Corp \(step)"
            let out = PlaceholderEngine.render(document: doc, values: values, context: ctx)
            XCTAssertTrue(out.contains("Acme Corp \(step)"))
        }
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - start) * 1000.0
        let avgMs = elapsedMs / Double(iterations)
        print("[EXP-COMP-INLINE-PERF macOS] avgKeystrokeRenderMs=\(String(format: "%.4f", avgMs))ms total200=\(String(format: "%.2f", elapsedMs))ms")
        XCTAssertLessThan(avgMs, 2.0, "EXP-COMP-INLINE-PERF exceeded 2 ms budget: \(avgMs) ms")
    }

    func testRequiredAndOptionalMergePrecedence() {
        let reqFirst = PlaceholderEngine.parse("Primary {{Client}} and optional {{optional: Client}}")
        XCTAssertEqual(reqFirst.fieldsByKey["client"]?.control.isOptional, false)

        let optFirst = PlaceholderEngine.parse("Optional {{optional: Client}} and required {{Client}}")
        XCTAssertEqual(optFirst.fieldsByKey["client"]?.control.isOptional, false)

        let bothOpt = PlaceholderEngine.parse("Optional {{optional: Client}} and also {{optional: Client}}")
        XCTAssertEqual(bothOpt.fieldsByKey["client"]?.control.isOptional, true)
    }
}
