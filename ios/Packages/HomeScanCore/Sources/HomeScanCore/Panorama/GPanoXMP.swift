import Foundation

/// Google Photo Sphere (GPano) XMP metadata, injected byte-wise into a JPEG as an APP1 segment.
/// Doing this in Core (instead of CGImageMetadata on device) makes it testable with exiftool on any machine.
public enum GPanoXMP {
    public static let namespace = "http://ns.google.com/photos/1.0/panorama/"
    static let xmpHeader = Array("http://ns.adobe.com/xap/1.0/".utf8) + [0]

    public static func packet(width: Int, height: Int) -> String {
        """
        <?xpacket begin="\u{FEFF}" id="W5M0MpCehiHzreSzNTczkc9d"?>
        <x:xmpmeta xmlns:x="adobe:ns:meta/" x:xmptk="Home Scan">
         <rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
          <rdf:Description rdf:about="" xmlns:GPano="\(namespace)">
           <GPano:ProjectionType>equirectangular</GPano:ProjectionType>
           <GPano:UsePanoramaViewer>True</GPano:UsePanoramaViewer>
           <GPano:FullPanoWidthPixels>\(width)</GPano:FullPanoWidthPixels>
           <GPano:FullPanoHeightPixels>\(height)</GPano:FullPanoHeightPixels>
           <GPano:CroppedAreaImageWidthPixels>\(width)</GPano:CroppedAreaImageWidthPixels>
           <GPano:CroppedAreaImageHeightPixels>\(height)</GPano:CroppedAreaImageHeightPixels>
           <GPano:CroppedAreaLeftPixels>0</GPano:CroppedAreaLeftPixels>
           <GPano:CroppedAreaTopPixels>0</GPano:CroppedAreaTopPixels>
          </rdf:Description>
         </rdf:RDF>
        </x:xmpmeta>
        <?xpacket end="w"?>
        """
    }

    /// Returns the JPEG with a GPano XMP APP1 segment inserted after SOI and any APP0/Exif APP1 segments.
    /// An existing XMP APP1 segment is replaced.
    public static func inject(into jpeg: Data, width: Int, height: Int) throws -> Data {
        let bytes = [UInt8](jpeg)
        guard bytes.count > 4, bytes[0] == 0xFF, bytes[1] == 0xD8 else { throw CoreError.invalidInput("not a JPEG") }
        let payload = xmpHeader + Array(packet(width: width, height: height).utf8)
        guard payload.count + 2 <= 0xFFFF else { throw CoreError.invalidInput("XMP too large") }
        let len = payload.count + 2
        let segment: [UInt8] = [0xFF, 0xE1, UInt8(len >> 8), UInt8(len & 0xFF)] + payload

        var out: [UInt8] = [0xFF, 0xD8]
        var i = 2
        var inserted = false
        while i + 4 <= bytes.count, bytes[i] == 0xFF {
            let marker = bytes[i + 1]
            let segLen = Int(bytes[i + 2]) << 8 | Int(bytes[i + 3])
            let isApp0 = marker == 0xE0
            let isApp1 = marker == 0xE1
            let isXMP = isApp1 && segLen >= 2 + xmpHeader.count && Array(bytes[(i + 4)..<(i + 4 + xmpHeader.count)]) == xmpHeader
            if isXMP { i += 2 + segLen; continue } // drop old XMP
            if isApp0 || isApp1 {
                out += bytes[i..<min(bytes.count, i + 2 + segLen)]
                i += 2 + segLen
                continue
            }
            break
        }
        if !inserted { out += segment; inserted = true }
        out += bytes[i...]
        return Data(out)
    }
}
