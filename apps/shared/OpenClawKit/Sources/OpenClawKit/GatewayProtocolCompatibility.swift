import OpenClawProtocol
import Foundation

public enum GatewayProtocolCompatibility {
    public static func compatibilityError(
        serverProtocol: Int,
        expectedProtocol: Int = GATEWAY_PROTOCOL_VERSION
    ) -> NSError?
    {
        guard serverProtocol != expectedProtocol else { return nil }
        return NSError(
            domain: "Gateway",
            code: 1002,
            userInfo: [
                NSLocalizedDescriptionKey:
                    "Gateway protocol mismatch (server=\(serverProtocol), client=\(expectedProtocol)). Update OpenClaw app or gateway.",
            ])
    }
}
