import Foundation
import Testing
@testable import HomeScanCore

@Suite("Tour data")
struct TourDataTests {
    @Test func decodesEveryFixture() throws {
        let fm = FileManager.default
        let fixtures = try fm.contentsOfDirectory(at: Fixture.root.appending(path: "shared/fixtures"), includingPropertiesForKeys: nil)
        var decoded = 0
        for dir in fixtures {
            let url = dir.appending(path: "tour-data.json")
            guard fm.fileExists(atPath: url.path) else { continue }
            let t = try JSONDecoder().decode(TourData.self, from: Data(contentsOf: url))
            #expect(t.schemaVersion == TourData.schemaVersion)
            #expect(!t.rooms.isEmpty)
            decoded += 1
        }
        #expect(decoded >= 1)
    }

    @Test func fixtureMatchesCore() throws {
        let g = try Fixture.geometry()
        let fixture = try JSONDecoder().decode(TourData.self, from: Data(contentsOf: Fixture.demoDir.appending(path: "tour-data.json")))
        let built = try JSONDecoder().decode(TourData.self, from: TourDataBuilder.build(geometry: g, lang: .pt).encoded())
        #expect(fixture == built, "fixture tour-data.json is stale: run node tools/gen-fixture.mjs")
    }

    @Test func schemaListsEveryKey() throws {
        // Every key Core encodes must appear in the JSON schema, and vice versa for required keys.
        let schema = try JSONSerialization.jsonObject(with: Data(contentsOf: Fixture.root.appending(path: "shared/tour-data.schema.json"))) as! [String: Any]
        let required = Set(schema["required"] as! [String])
        let t = TourDataBuilder.build(geometry: try Fixture.geometry(), lang: .en)
        let obj = try JSONSerialization.jsonObject(with: t.encoded()) as! [String: Any]
        #expect(Set(obj.keys).subtracting(["contact"]) == required.subtracting(["contact"]))
        let props = schema["properties"] as! [String: Any]
        #expect(Set(props.keys) == Set(obj.keys).union(["contact"]))
    }

    @Test func scriptTagEscaping() throws {
        var g = try Fixture.geometry()
        g.title = "Evil </script><script>alert(1)</script> <!-- x \u{2028}"
        let t = TourDataBuilder.build(geometry: g, lang: .pt)
        let json = try t.scriptSafeJSON()
        #expect(!json.contains("</script"))
        #expect(!json.lowercased().contains("</"))
        #expect(!json.contains("<!--"))
        #expect(!json.contains("\u{2028}"))
        // Still valid JSON that round-trips to the same title.
        let back = try JSONDecoder().decode(TourData.self, from: Data(json.utf8))
        #expect(back.project.title == g.title)
        let html = try TourData.inject(t, into: "<script type=\"application/json\" id=\"tour-data\">__HOMESCAN_TOUR_DATA__</script>")
        #expect(html.components(separatedBy: "</script>").count == 2)
        #expect(throws: CoreError.self) { try TourData.inject(t, into: "<html></html>") }
    }

    @Test func englishNamesAndAddressToggle() throws {
        let g = try Fixture.geometry()
        let en = TourDataBuilder.build(geometry: g, lang: .en, showAddress: false)
        #expect(en.rooms.map(\.name).contains("Bathroom"))
        #expect(en.project.address == nil)
        #expect(en.project.tipologia == "T2")
        #expect(en.spots.count == 4)
        #expect(en.rooms.first { $0.name == "Balcony" }?.exterior == true)
    }

    @Test func exportPlannerNamesAndSlug() throws {
        #expect(ExportPlanner.slug("T2 Almada · Rua Capitão Leitão") == "t2-almada-rua-capitao-leitao")
        #expect(ExportPlanner.slug("   ") == "home-scan")
        let g = try Fixture.geometry()
        let files = ExportPlanner.files(for: [.tour, .panoJPEG, .obj], geometry: g).map(\.path)
        #expect(files.contains("t2-almada-rua-capitao-leitao-tour.html"))
        #expect(files.contains("t2-almada-rua-capitao-leitao-sala-360.jpg"))
        #expect(files.contains("t2-almada-rua-capitao-leitao.mtl"))
        #expect(ExportPlanner.shouldZip(fileCount: 4) && !ExportPlanner.shouldZip(fileCount: 3))
        #expect(ExportFormat.panoJPEG.isDefault(hasSpots: true) && !ExportFormat.panoJPEG.isDefault(hasSpots: false))
        let est = ExportPlanner.estimatedBytes(.glb, ExportEstimateInput(geometry: g))
        let real = try GLBWriter.write(HouseMeshBuilder.build(g)).count
        #expect(Double(est) / Double(real) > 0.7 && Double(est) / Double(real) < 1.5)
    }

    @Test func geometryRoundTripIsVersioned() throws {
        let g = try Fixture.geometry()
        let back = try ProjectGeometry.decode(g.encoded())
        #expect(back == g)
        var future = try JSONSerialization.jsonObject(with: g.encoded()) as! [String: Any]
        future["version"] = 99
        #expect(throws: CoreError.unsupportedVersion(99)) { try ProjectGeometry.decode(JSONSerialization.data(withJSONObject: future)) }
    }
}
