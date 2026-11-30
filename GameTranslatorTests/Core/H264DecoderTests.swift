import CoreMedia
import CoreVideo
import Foundation
import Testing
import VideoToolbox
@testable import GameTranslator

struct AnnexBTests {
    @Test func splitsOnBothStartCodes() {
        let bytes: [UInt8] = [0, 0, 0, 1, 0x67, 1, 2, 0, 0, 1, 0x68, 3, 0, 0, 0, 1, 0x65, 4, 5, 0]
        let units = bytes.withUnsafeBufferPointer { AnnexB.units($0).map { Array(bytes[$0]) } }
        #expect(units == [[0x67, 1, 2], [0x68, 3], [0x65, 4, 5]])
        #expect(AnnexB.type(of: 0x67) == 7 && AnnexB.type(of: 0x65) == 5)
    }

    @Test func emptyAndGarbage() {
        #expect([UInt8]().withUnsafeBufferPointer { AnnexB.units($0) }.isEmpty)
        #expect([UInt8](repeating: 7, count: 10).withUnsafeBufferPointer { AnnexB.units($0) }.isEmpty)
    }
}

/// Encodes real H.264 with VideoToolbox, as the console would send it (Annex B), and decodes it back.
struct H264DecoderTests {
    @Test func decodesWhatTheEncoderMade() throws {
        let stream = try Self.encodedAnnexB(width: 640, height: 360, frames: 5)
        #expect(stream.count == 5)
        let decoder = H264Decoder()
        var pictures = 0
        for unit in stream {
            let picture = try unit.withUnsafeBufferPointer { try decoder.decode($0) }
            if let picture {
                pictures += 1
                #expect(CVPixelBufferGetWidth(picture) == 640)
                #expect(CVPixelBufferGetHeight(picture) == 360)
                #expect(CVPixelBufferGetPlaneCount(picture) == 2)
            }
        }
        #expect(pictures >= 4)
    }

    @Test func picturesWithoutParametersFail() {
        let decoder = H264Decoder()
        let slice: [UInt8] = [0, 0, 0, 1, 0x65, 0x88, 0x84, 0x00]
        #expect(throws: H264Decoder.Failure.self) { try slice.withUnsafeBufferPointer { try decoder.decode($0) } }
    }

    // MARK: Encoding

    private final class Collected: @unchecked Sendable {
        var units: [[UInt8]] = []
    }

    static func encodedAnnexB(width: Int32, height: Int32, frames: Int) throws -> [[UInt8]] {
        var session: VTCompressionSession?
        let collected = Collected()
        let status = VTCompressionSessionCreate(
            allocator: nil, width: width, height: height, codecType: kCMVideoCodecType_H264, encoderSpecification: nil,
            imageBufferAttributes: nil, compressedDataAllocator: nil, outputCallback: nil, refcon: nil,
            compressionSessionOut: &session
        )
        guard status == noErr, let session else { throw H264Decoder.Failure.sessionFailed(status) }
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_RealTime, value: kCFBooleanTrue)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_AllowFrameReordering, value: kCFBooleanFalse)
        for index in 0..<frames {
            var buffer: CVPixelBuffer?
            CVPixelBufferCreate(nil, Int(width), Int(height), kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, nil, &buffer)
            guard let buffer else { continue }
            CVPixelBufferLockBaseAddress(buffer, [])
            if let luma = CVPixelBufferGetBaseAddressOfPlane(buffer, 0) {
                memset(luma, Int32(40 + index * 30), CVPixelBufferGetBytesPerRowOfPlane(buffer, 0) * Int(height))
            }
            if let chroma = CVPixelBufferGetBaseAddressOfPlane(buffer, 1) {
                memset(chroma, 128, CVPixelBufferGetBytesPerRowOfPlane(buffer, 1) * Int(height) / 2)
            }
            CVPixelBufferUnlockBaseAddress(buffer, [])
            VTCompressionSessionEncodeFrame(
                session, imageBuffer: buffer, presentationTimeStamp: CMTime(value: CMTimeValue(index), timescale: 30),
                duration: .invalid, frameProperties: nil, infoFlagsOut: nil
            ) { status, _, sample in
                guard status == noErr, let sample else { return }
                collected.units.append(annexB(sample))
            }
        }
        VTCompressionSessionCompleteFrames(session, untilPresentationTimeStamp: .invalid)
        VTCompressionSessionInvalidate(session)
        return collected.units
    }

    /// AVCC (length-prefixed) → Annex B, with SPS and PPS in front of key frames like the console sends.
    private static func annexB(_ sample: CMSampleBuffer) -> [UInt8] {
        var out: [UInt8] = []
        let start: [UInt8] = [0, 0, 0, 1]
        if let format = CMSampleBufferGetFormatDescription(sample) {
            for index in 0..<2 {
                var pointer: UnsafePointer<UInt8>?
                var size = 0
                if CMVideoFormatDescriptionGetH264ParameterSetAtIndex(
                    format, parameterSetIndex: index, parameterSetPointerOut: &pointer, parameterSetSizeOut: &size,
                    parameterSetCountOut: nil, nalUnitHeaderLengthOut: nil
                ) == noErr, let pointer {
                    out += start + Array(UnsafeBufferPointer(start: pointer, count: size))
                }
            }
        }
        guard let block = CMSampleBufferGetDataBuffer(sample) else { return out }
        var length = 0
        var pointer: UnsafeMutablePointer<CChar>?
        CMBlockBufferGetDataPointer(block, atOffset: 0, lengthAtOffsetOut: nil, totalLengthOut: &length, dataPointerOut: &pointer)
        guard let pointer else { return out }
        let bytes = UnsafeRawPointer(pointer).assumingMemoryBound(to: UInt8.self)
        var offset = 0
        while offset + 4 <= length {
            let size = Int(bytes[offset]) << 24 | Int(bytes[offset + 1]) << 16 | Int(bytes[offset + 2]) << 8 | Int(bytes[offset + 3])
            offset += 4
            guard offset + size <= length else { break }
            out += start + Array(UnsafeBufferPointer(start: bytes + offset, count: size))
            offset += size
        }
        return out
    }
}

@MainActor
struct StreamPipelineTests {
    @Test func decodedFramesReachTheDisplay() async throws {
        let stream = try H264DecoderTests.encodedAnnexB(width: 1280, height: 720, frames: 6)
        let queue = DispatchQueue(label: "test.subtitles")
        let settings = InMemorySettingsStore()
        let subtitles = SubtitleSession(
            queue: queue,
            reader: SubtitleReader(fast: { _, _, _ in [] }, careful: { _, _, _ in [] }),
            translator: SubtitleTranslator(
                phrases: PhraseBook(entries: [:]),
                memory: TranslationCache(fileURL: URL.temporaryDirectory.appending(path: UUID().uuidString)),
                device: nil, server: nil
            ),
            settings: settings, pairs: MemoryPairedTVStore(), report: { _ in }
        )
        let display = FrameDisplay()
        let pipeline = StreamPipeline(display: display, subtitles: subtitles, queue: queue, settings: settings)
        for unit in stream {
            #expect(unit.withUnsafeBufferPointer { pipeline.receive($0, framesLost: 0) })
        }
        let stats = pipeline.stats
        #expect(stats.buffers == 6)
        #expect(stats.errors == 0)
        #expect(stats.decoded >= 5)
        #expect(stats.width == 1280 && stats.height == 720)
        #expect(!stats.display.hasPrefix("failed"))
    }
}
