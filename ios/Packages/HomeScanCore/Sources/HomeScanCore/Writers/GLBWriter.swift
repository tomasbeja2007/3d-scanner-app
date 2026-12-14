import Foundation

/// glTF 2.0 binary writer. Right-handed, Y-up, metres — identical to ARKit, so no conversion.
/// Layout: 12-byte header, JSON chunk (space-padded to 4), BIN chunk (zero-padded to 4).
public enum GLBWriter {
    public static func write(_ mesh: HouseMesh, generator: String = "Home Scan") throws -> Data {
        var bin = Data()
        var bufferViews: [[String: Any]] = []
        var accessors: [[String: Any]] = []
        var meshes: [[String: Any]] = []
        var nodes: [[String: Any]] = []
        let materialIndex = Dictionary(uniqueKeysWithValues: mesh.materials.enumerated().map { ($1.role, $0) })

        func align4() { while bin.count % 4 != 0 { bin.append(0) } }
        func appendView<T>(_ values: [T], target: Int) -> Int {
            align4()
            let offset = bin.count
            values.withUnsafeBytes { bin.append(contentsOf: $0) }
            bufferViews.append(["buffer": 0, "byteOffset": offset, "byteLength": values.count * MemoryLayout<T>.stride, "target": target])
            return bufferViews.count - 1
        }

        for node in mesh.nodes {
            var prims: [[String: Any]] = []
            for p in node.primitives where !p.isEmpty {
                let posView = appendView(p.positions.map { $0.littleEndianSafe }, target: 34962)
                let b = p.bounds
                accessors.append(["bufferView": posView, "componentType": 5126, "count": p.vertexCount, "type": "VEC3",
                                  "min": b.min.map(Double.init), "max": b.max.map(Double.init)])
                let posAcc = accessors.count - 1
                let nView = appendView(p.normals.map { $0.littleEndianSafe }, target: 34962)
                accessors.append(["bufferView": nView, "componentType": 5126, "count": p.vertexCount, "type": "VEC3"])
                let nAcc = accessors.count - 1
                let iView = appendView(p.indices.map { $0.littleEndian }, target: 34963)
                accessors.append(["bufferView": iView, "componentType": 5125, "count": p.indices.count, "type": "SCALAR"])
                let iAcc = accessors.count - 1
                prims.append(["attributes": ["POSITION": posAcc, "NORMAL": nAcc], "indices": iAcc,
                              "material": materialIndex[p.material] ?? 0, "mode": 4])
            }
            guard !prims.isEmpty else { continue }
            meshes.append(["name": node.name, "primitives": prims])
            nodes.append(["name": node.name, "mesh": meshes.count - 1, "extras": ["roomId": node.roomId]])
        }
        align4()

        let materials: [[String: Any]] = mesh.materials.map { m in
            let (r, g, b) = m.color.linear
            return ["name": m.role, "doubleSided": false,
                    "pbrMetallicRoughness": ["baseColorFactor": [r, g, b, 1.0], "metallicFactor": 0.0, "roughnessFactor": 0.9]]
        }
        var json: [String: Any] = [
            "asset": ["version": "2.0", "generator": generator],
            "scene": 0,
            "scenes": [["name": "House", "nodes": Array(0..<nodes.count)]],
            "nodes": nodes,
            "meshes": meshes,
            "materials": materials,
            "accessors": accessors,
            "bufferViews": bufferViews,
            "buffers": [["byteLength": bin.count]],
        ]
        if nodes.isEmpty { json["scenes"] = [["name": "House", "nodes": [Int]()]] }
        var jsonData = try JSONSerialization.data(withJSONObject: json, options: [.sortedKeys])
        while jsonData.count % 4 != 0 { jsonData.append(0x20) }

        var out = Data()
        func u32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { out.append(contentsOf: $0) } }
        let total = 12 + 8 + jsonData.count + (bin.isEmpty ? 0 : 8 + bin.count)
        u32(0x4654_6C67) // "glTF"
        u32(2)
        u32(UInt32(total))
        u32(UInt32(jsonData.count)); u32(0x4E4F_534A) // "JSON"
        out.append(jsonData)
        if !bin.isEmpty {
            u32(UInt32(bin.count)); u32(0x004E_4942) // "BIN\0"
            out.append(bin)
        }
        return out
    }
}

extension Float {
    /// All supported platforms are little-endian; kept explicit for readability.
    var littleEndianSafe: Float { Float(bitPattern: bitPattern.littleEndian) }
}
