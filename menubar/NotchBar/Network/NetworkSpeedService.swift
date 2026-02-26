import Combine
import Foundation

struct SpeedSample: Sendable, Equatable {
    let rxBytesPerSec: Double
    let txBytesPerSec: Double
    let timestamp: Date
}

@MainActor
protocol NetworkSpeedProviding: AnyObject {
    func start()
    func stop()
    var onSample: ((SpeedSample) -> Void)? { get set }
}

@MainActor
final class NetworkSpeedService: ObservableObject, NetworkSpeedProviding {
    @Published private(set) var latestSample = SpeedSample(rxBytesPerSec: 0, txBytesPerSec: 0, timestamp: .now)
    @Published private(set) var average10SecondSample = SpeedSample(rxBytesPerSec: 0, txBytesPerSec: 0, timestamp: .now)

    var onSample: ((SpeedSample) -> Void)?

    private let alpha: Double
    private var timer: DispatchSourceTimer?
    private var history = [SpeedSample]()
    private var previousCounter: (rx: UInt64, tx: UInt64)?
    private var previousDate: Date?
    private var smoothedRx = 0.0
    private var smoothedTx = 0.0

    private var refreshInterval: TimeInterval = 1.0
    private let queue = DispatchQueue(label: "com.notchbar.network-speed")

    init(alpha: Double = 0.35) {
        self.alpha = max(0.01, min(0.99, alpha))
    }

    func start() {
        start(refreshInterval: refreshInterval)
    }

    func start(refreshInterval: TimeInterval) {
        self.refreshInterval = max(0.5, min(2.0, refreshInterval))
        stop()
        previousCounter = readNetworkCounters()
        previousDate = .now

        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + self.refreshInterval, repeating: self.refreshInterval)
        timer.setEventHandler { [weak self] in
            self?.sampleOnce()
        }
        timer.resume()
        self.timer = timer
        AppLogger.network.info("Network speed timer started")
    }

    func stop() {
        timer?.cancel()
        timer = nil
    }

    private func sampleOnce() {
        let now = Date()
        guard let current = readNetworkCounters() else {
            return
        }
        guard let previousCounter, let previousDate else {
            self.previousCounter = current
            self.previousDate = now
            return
        }

        let elapsed = max(0.000_1, now.timeIntervalSince(previousDate))
        let deltaRx = max(0, Double(current.rx &- previousCounter.rx))
        let deltaTx = max(0, Double(current.tx &- previousCounter.tx))
        let instantRx = deltaRx / elapsed
        let instantTx = deltaTx / elapsed
        smoothedRx = Self.ema(previous: smoothedRx, current: instantRx, alpha: alpha)
        smoothedTx = Self.ema(previous: smoothedTx, current: instantTx, alpha: alpha)

        let sample = SpeedSample(rxBytesPerSec: smoothedRx, txBytesPerSec: smoothedTx, timestamp: now)
        self.previousCounter = current
        self.previousDate = now

        Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            latestSample = sample
            history.append(sample)
            history = history.filter { now.timeIntervalSince($0.timestamp) <= 10.0 }
            average10SecondSample = Self.average(from: history, at: now)
            onSample?(sample)
        }
    }

    nonisolated static func ema(previous: Double, current: Double, alpha: Double) -> Double {
        if previous == 0 {
            return current
        }
        return previous + alpha * (current - previous)
    }

    nonisolated static func average(from history: [SpeedSample], at timestamp: Date) -> SpeedSample {
        guard !history.isEmpty else {
            return SpeedSample(rxBytesPerSec: 0, txBytesPerSec: 0, timestamp: timestamp)
        }
        let rx = history.reduce(0) { $0 + $1.rxBytesPerSec } / Double(history.count)
        let tx = history.reduce(0) { $0 + $1.txBytesPerSec } / Double(history.count)
        return SpeedSample(rxBytesPerSec: rx, txBytesPerSec: tx, timestamp: timestamp)
    }

    nonisolated static func formatSpeed(_ bytesPerSecond: Double, unit: SpeedUnit) -> String {
        let valueInBytes = max(0, bytesPerSecond)
        let baseValue: Double
        let suffixes: [String]

        switch unit {
        case .bytesPerSecond:
            baseValue = valueInBytes
            suffixes = ["B/s", "KB/s", "MB/s", "GB/s"]
        case .bitsPerSecond:
            baseValue = valueInBytes * 8.0
            suffixes = ["b/s", "Kb/s", "Mb/s", "Gb/s"]
        }

        var value = baseValue
        var unitIndex = 0
        while value >= 1024, unitIndex < suffixes.count - 1 {
            value /= 1024
            unitIndex += 1
        }
        if value >= 100 {
            return String(format: "%.0f%@", value, suffixes[unitIndex])
        }
        if value >= 10 {
            return String(format: "%.1f%@", value, suffixes[unitIndex])
        }
        return String(format: "%.2f%@", value, suffixes[unitIndex])
    }

    private func readNetworkCounters() -> (rx: UInt64, tx: UInt64)? {
        var addressList: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&addressList) == 0, let firstAddress = addressList else {
            return nil
        }
        defer {
            freeifaddrs(addressList)
        }

        var rxTotal: UInt64 = 0
        var txTotal: UInt64 = 0
        var pointer: UnsafeMutablePointer<ifaddrs>? = firstAddress

        while let interface = pointer?.pointee {
            defer {
                pointer = interface.ifa_next
            }

            guard let addr = interface.ifa_addr else {
                continue
            }
            guard addr.pointee.sa_family == UInt8(AF_LINK) else {
                continue
            }
            guard let name = String(validatingUTF8: interface.ifa_name), !name.hasPrefix("lo") else {
                continue
            }
            guard (interface.ifa_flags & UInt32(IFF_UP)) != 0 else {
                continue
            }
            guard let dataPointer = interface.ifa_data else {
                continue
            }

            let networkData = dataPointer.assumingMemoryBound(to: if_data.self).pointee
            rxTotal += UInt64(networkData.ifi_ibytes)
            txTotal += UInt64(networkData.ifi_obytes)
        }

        return (rx: rxTotal, tx: txTotal)
    }
}
