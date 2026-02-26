import CoreGraphics

typealias CGSConnectionID = Int32

@_silgen_name("CGSMainConnectionID")
private func CGSMainConnectionID() -> CGSConnectionID

@_silgen_name("CGSGetProcessMenuBarWindowList")
private func CGSGetProcessMenuBarWindowList(
    _ cid: CGSConnectionID,
    _ targetCID: CGSConnectionID,
    _ count: Int32,
    _ list: UnsafeMutablePointer<CGWindowID>,
    _ outCount: inout Int32
) -> CGError

enum PrivateCGS {
    static func menuBarWindowIDs(for targetConnectionID: CGSConnectionID) -> [CGWindowID] {
        let connectionID = CGSMainConnectionID()
        guard connectionID != 0 else {
            return []
        }

        var count: Int32 = 0
        let maxCount: Int32 = 512
        var buffer = [CGWindowID](repeating: 0, count: Int(maxCount))
        let error = CGSGetProcessMenuBarWindowList(
            connectionID,
            targetConnectionID,
            maxCount,
            &buffer,
            &count
        )

        guard error == .success, count > 0 else {
            return []
        }
        return Array(buffer.prefix(Int(count)))
    }
}
