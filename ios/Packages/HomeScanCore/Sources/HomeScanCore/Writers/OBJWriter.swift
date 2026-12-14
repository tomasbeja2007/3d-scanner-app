import Foundation

/// Wavefront OBJ + MTL. One group per room and role, Y-up, metres, `Kd` colours.
public enum OBJWriter {
    public static func write(_ mesh: HouseMesh, mtlFileName: String = "house.mtl") -> String {
        var s = "# Home Scan export — units: metres, Y up\nmtllib \(mtlFileName)\n"
        var vBase = 0
        for node in mesh.nodes {
            let obj = sanitize(node.name)
            s += "o \(obj)\n"
            for p in node.primitives where !p.isEmpty {
                s += "g \(obj)_\(sanitize(p.material))\nusemtl \(sanitize(p.material))\n"
                for i in 0..<p.vertexCount {
                    s += "v \(fmt(p.positions[i * 3])) \(fmt(p.positions[i * 3 + 1])) \(fmt(p.positions[i * 3 + 2]))\n"
                }
                for i in 0..<p.vertexCount {
                    s += "vn \(fmt(p.normals[i * 3])) \(fmt(p.normals[i * 3 + 1])) \(fmt(p.normals[i * 3 + 2]))\n"
                }
                var k = 0
                while k < p.indices.count {
                    let a = Int(p.indices[k]) + vBase + 1, b = Int(p.indices[k + 1]) + vBase + 1, c = Int(p.indices[k + 2]) + vBase + 1
                    s += "f \(a)//\(a) \(b)//\(b) \(c)//\(c)\n"
                    k += 3
                }
                vBase += p.vertexCount
            }
        }
        return s
    }

    public static func writeMTL(_ mesh: HouseMesh) -> String {
        var s = "# Home Scan materials\n"
        for m in mesh.materials {
            s += "newmtl \(sanitize(m.role))\nKa 0 0 0\nKd \(fmt(m.color.r)) \(fmt(m.color.g)) \(fmt(m.color.b))\nKs 0 0 0\nd 1\nillum 1\n\n"
        }
        return s
    }

    /// OBJ names can't contain whitespace.
    static func sanitize(_ s: String) -> String {
        String(s.map { $0.isWhitespace ? "_" : $0 })
    }

    static func fmt(_ v: Float) -> String { fmt(Double(v)) }
    static func fmt(_ v: Double) -> String {
        let r = v.rounded(toPlaces: 5)
        if r == r.rounded() { return String(Int(r)) }
        return String(r)
    }
}
