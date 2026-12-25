import Foundation
import IOKit
import IOKit.hid
import ThunkCore

final class MotionSensor {
    enum Failure: Error { case notFound, cannotOpen(IOReturn) }

    var onSample: ((MotionSample) -> Void)?

    private static let accelerometer = 3, gyroscope = 9
    private static let period = 1.0 / 800

    private final class Stream {
        let device: IOHIDDevice
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)
        init(_ d: IOHIDDevice) { device = d }
        deinit { buffer.deallocate() }
    }
    private var streams: [Stream] = []
    private var runLoop: CFRunLoop?
    private var finished: DispatchSemaphore?

    private var rotation = SIMD3<Double>.zero
    private var clock = 0.0
    private var sequence: UInt16 = 0

    deinit { stop() }

    func start() throws {
        stop()
        guard let accel = Self.find(Self.accelerometer) else { throw Failure.notFound }
        Self.setStreaming(true)
        let r = IOHIDDeviceOpen(accel, IOOptionBits(kIOHIDOptionsTypeNone))
        guard r == kIOReturnSuccess else { throw Failure.cannotOpen(r) }
        clock = 0
        rotation = .zero
        let main = Stream(accel)
        streams = [main]
        let me = Unmanaged.passUnretained(self).toOpaque()
        IOHIDDeviceRegisterInputReportCallback(accel, main.buffer, 64, { context, _, _, _, _, report, length in
            guard let context, length >= 18 else { return }
            let raw = UnsafeRawBufferPointer(start: report, count: length)
            Unmanaged<MotionSensor>.fromOpaque(context).takeUnretainedValue().acceleration(raw)
        }, me)
        if let gyro = Self.find(Self.gyroscope), IOHIDDeviceOpen(gyro, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess {
            let s = Stream(gyro)
            streams.append(s)
            IOHIDDeviceRegisterInputReportCallback(gyro, s.buffer, 64, { context, _, _, _, _, report, length in
                guard let context, length >= 18 else { return }
                Unmanaged<MotionSensor>.fromOpaque(context).takeUnretainedValue()
                    .rotation = MotionSensor.vector(UnsafeRawBufferPointer(start: report, count: length))
            }, me)
        }

        let ready = DispatchSemaphore(value: 0)
        let devices = streams.map(\.device)
        let thread = Thread { [weak self] in
            let mode = CFRunLoopMode.defaultMode.rawValue
            self?.runLoop = CFRunLoopGetCurrent()
            for d in devices { IOHIDDeviceScheduleWithRunLoop(d, CFRunLoopGetCurrent(), mode) }
            ready.signal()
            CFRunLoopRun()
            for d in devices {
                IOHIDDeviceUnscheduleFromRunLoop(d, CFRunLoopGetCurrent(), mode)
                IOHIDDeviceClose(d, IOOptionBits(kIOHIDOptionsTypeNone))
            }
            ready.signal()
        }
        thread.name = "Thunk sensor"
        thread.qualityOfService = .userInteractive
        finished = ready
        thread.start()
        ready.wait()
    }

    func stop() {
        guard let runLoop else { return }
        CFRunLoopPerformBlock(runLoop, CFRunLoopMode.defaultMode.rawValue) { CFRunLoopStop(CFRunLoopGetCurrent()) }
        CFRunLoopWakeUp(runLoop)
        _ = finished?.wait(timeout: .now() + 1)
        self.runLoop = nil
        streams = []
        Self.setStreaming(false)
    }

    private static func vector(_ raw: UnsafeRawBufferPointer) -> SIMD3<Double> {
        func v(_ o: Int) -> Double { Double(Int32(littleEndian: raw.loadUnaligned(fromByteOffset: o, as: Int32.self))) / 65536 }
        return SIMD3(v(6), v(10), v(14))
    }

    private func acceleration(_ raw: UnsafeRawBufferPointer) {
        let seq = UInt16(littleEndian: raw.loadUnaligned(fromByteOffset: 0, as: UInt16.self))
        let now = ProcessInfo.processInfo.systemUptime
        let next = clock + Double(seq &- sequence) * Self.period
        let error = now - next
        clock = clock == 0 || abs(error) > 0.05 ? max(now, clock) : next + error * 0.02
        sequence = seq
        onSample?(MotionSample(t: clock, a: Self.vector(raw), g: rotation))
    }

    private static func services(_ name: String) -> [io_service_t] {
        var it: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(name), &it) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(it) }
        var out: [io_service_t] = []
        while case let s = IOIteratorNext(it), s != 0 { out.append(s) }
        return out
    }

    private static func usage(_ s: io_service_t) -> Int? {
        func int(_ key: String) -> Int? {
            IORegistryEntryCreateCFProperty(s, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? Int
        }
        return int("PrimaryUsagePage") == 0xFF00 ? int("PrimaryUsage") : nil
    }

    private static func find(_ wanted: Int) -> IOHIDDevice? {
        let all = services("AppleSPUHIDDevice")
        defer { all.forEach { IOObjectRelease($0) } }
        return all.first { usage($0) == wanted }.flatMap { IOHIDDeviceCreate(kCFAllocatorDefault, $0) }
    }

    private static func setStreaming(_ on: Bool) {
        let all = services("AppleSPUHIDDriver")
        defer { all.forEach { IOObjectRelease($0) } }
        for s in all where [accelerometer, gyroscope].contains(usage(s)) {
            for key in ["SensorPropertyReportingState", "SensorPropertyPowerState"] {
                IORegistryEntrySetCFProperty(s, key as CFString, (on ? 1 : 0) as CFNumber)
            }
            if on { IORegistryEntrySetCFProperty(s, "ReportInterval" as CFString, 1000 as CFNumber) }
        }
    }
}
