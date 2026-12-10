import Foundation
import AVFoundation
import VideoToolbox

// 生产错误类型位于依赖 UIKit 的配置文件；此独立 macOS 验证入口只替代错误容器，不替代编解码器。
struct ConfigurationError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

/// VT 可从不同线程回调；每次 complete/wait 后取走本帧结果，避免测试自身产生数据竞争。
final class Capture<T> {
    private let lock = NSLock()
    private var value: T?
    func store(_ value: T) { lock.lock(); self.value = value; lock.unlock() }
    func take() -> T? { lock.lock(); defer { lock.unlock() }; defer { value = nil }; return value }
}

@main
struct CarLinkVideoSmoke {
    static func main() throws {
        try roundTrip(height: 720)
        try roundTrip(height: 640)
    }

    static func roundTrip(height: Int) throws {
        var buffer: CVPixelBuffer?
        let status = CVPixelBufferCreate(kCFAllocatorDefault, 1280, height, kCVPixelFormatType_32BGRA,
            [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &buffer)
        guard status == kCVReturnSuccess, let buffer else { throw ConfigurationError("Cannot allocate test image") }
        CVPixelBufferLockBaseAddress(buffer, [])
        let stride = CVPixelBufferGetBytesPerRow(buffer)
        let bytes = CVPixelBufferGetBaseAddress(buffer)!.assumingMemoryBound(to: UInt8.self)
        for y in 0..<height {
            for x in 0..<1280 {
                let offset = y * stride + x * 4
                bytes[offset] = 30; bytes[offset + 1] = 180; bytes[offset + 2] = 70; bytes[offset + 3] = 255
            }
        }
        CVPixelBufferUnlockBaseAddress(buffer, [])

        let sourceFrame = Capture<Result<H264EncodedFrame, Error>>()
        let source = try H264Encoder(width: 1280, height: height, fps: 30, bitrate: 8_000_000,
            profileLevel: kVTProfileLevel_H264_High_3_1, output: sourceFrame.store)
        let converter = CarLinkH264Video()
        var recoveryRequests = 0
        converter.onNeedsKeyframe = { recoveryRequests += 1 }
        var parameters = VideoParameterSets(codec: .h264)
        let decoded = Capture<CVPixelBuffer>()
        let decodeFailure = Capture<Error>()
        var receiver: TailingH264Decoder?
        var outputs = 0
        var keyframes = 0
        // 同时覆盖 P 帧、车机请求 IDR、停止后重建；只在内存使用纯色测试图，不保存画面。
        for index in 0..<36 {
            if index == 12 { converter.requestKeyframe() }
            if index == 18 {
                // 注入实车出现的 VT 状态码，再实际重建编解码链；不能替代真机相机占用验证。
                guard converter.recoverAfterVideoFailure(TailingH264DecoderError.decode(-12911)), recoveryRequests > 0 else {
                    throw ConfigurationError("Recoverable decoder fault terminated media recovery")
                }
                guard converter.recoverAfterVideoFailure(TailingH264DecoderError.create(-12911)),
                      !converter.recoverAfterVideoFailure(TailingH264DecoderError.invalidConfiguration) else {
                    throw ConfigurationError("Temporary decoder creation failure was not distinguished from malformed configuration")
                }
                Thread.sleep(forTimeInterval: 1.05)
            }
            if index == 24 { converter.reset(); receiver?.invalidate(); receiver = nil }
            try source.encode(buffer, presentationTime: CMTime(value: Int64(index), timescale: 30), forceKeyframe: [0,18,24].contains(index))
            source.complete()
            guard let input = try sourceFrame.take()?.get(), let output = try converter.convert(input.data) else {
                throw ConfigurationError("Video conversion did not produce a frame")
            }
            let units = try AnnexB.units(in: output)
            for unit in units { _ = parameters.absorb(unit) }
            let config = try parameters.decoderConfigurationRecord()
            guard config[1] == 66, config[2] & 0x40 != 0, config[3] <= 31 else {
                throw ConfigurationError("Actual SPS does not match constrained Baseline Level <= 3.1")
            }
            let key = units.contains { VideoCodec.h264.isRandomAccess($0) }
            if [0, 12, 18, 24].contains(index), !key { throw ConfigurationError("Requested IDR missing") }
            if receiver == nil {
                receiver = try TailingH264Decoder(configuration: config, output: decoded.store, failure: decodeFailure.store)
            }
            let picture = units.filter { VideoCodec.h264.parameterSet($0) == nil }
            try receiver!.decode(AnnexB.lengthPrefixed(picture), presentationTimeMicroseconds: Int64(index) * 33_333, isKeyframe: key)
            receiver!.waitForFrames()
            if let failure = decodeFailure.take() { throw failure }
            guard let image = decoded.take(), CVPixelBufferGetWidth(image) == 1280, CVPixelBufferGetHeight(image) == height else {
                throw ConfigurationError("Converted frame cannot be decoded at the negotiated size")
            }
            CVPixelBufferLockBaseAddress(image, .readOnly)
            let color = CVPixelBufferGetBaseAddress(image)!.assumingMemoryBound(to: UInt8.self)
            let matches = abs(Int(color[0]) - 30) < 25 && abs(Int(color[1]) - 180) < 25 && abs(Int(color[2]) - 70) < 25
            CVPixelBufferUnlockBaseAddress(image, .readOnly)
            guard matches else { throw ConfigurationError("Decoded picture differs from the source") }
            outputs += 1; keyframes += key ? 1 : 0
        }
        receiver?.invalidate(); converter.reset(); source.invalidate()
        print("Video round trip passed: 1280x\(height), \(outputs) actual frames, \(keyframes) IDR frames; including reset and -12911 recovery.")
    }
}
