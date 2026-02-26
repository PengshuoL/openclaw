import Foundation
import XCTest
@testable import NotchBar

final class NetworkSpeedServiceTests: XCTestCase {
    func testEmaUsesCurrentValueWhenPreviousIsZero() {
        let value = NetworkSpeedService.ema(previous: 0, current: 1024, alpha: 0.35)
        XCTAssertEqual(value, 1024, accuracy: 0.001)
    }

    func testEmaMovesTowardCurrentValue() {
        let value = NetworkSpeedService.ema(previous: 1000, current: 2000, alpha: 0.5)
        XCTAssertEqual(value, 1500, accuracy: 0.001)
    }

    func testAverageReturnsZeroForEmptyHistory() {
        let sample = NetworkSpeedService.average(from: [], at: .distantPast)
        XCTAssertEqual(sample.rxBytesPerSec, 0, accuracy: 0.001)
        XCTAssertEqual(sample.txBytesPerSec, 0, accuracy: 0.001)
    }

    func testFormatBytesSpeed() {
        let speed = NetworkSpeedService.formatSpeed(1_572_864, unit: .bytesPerSecond)
        XCTAssertTrue(speed.contains("MB/s"))
    }

    func testFormatBitsSpeed() {
        let speed = NetworkSpeedService.formatSpeed(125_000, unit: .bitsPerSecond)
        XCTAssertTrue(speed.contains("Kb/s") || speed.contains("Mb/s"))
    }
}
