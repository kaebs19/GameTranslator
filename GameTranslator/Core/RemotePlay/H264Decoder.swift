#if REMOTE_PLAY
// Remote Play builds only (Debug, TestFlight). The App Store build has no PlayStation
// or TV-setup code and does not link chiaki (AGPL): see Docs/APP_STORE_BUILD.md.

import CoreMedia
import Foundation
import VideoToolbox

/// Splits an Annex B byte stream (start codes 00 00 01 / 00 00 00 01) into NAL units. Pure, tested.
nonisolated enum AnnexB {
    static func units(_ bytes: UnsafeBufferPointer<UInt8>) -> [Range<Int>] {
        var starts: [(header: Int, payload: Int)] = []
        var i = 0
        let n = bytes.count
        while i + 2 < n {
            if bytes[i] == 0, bytes[i + 1] == 0 {
                if bytes[i + 2] == 1 {
                    starts.append((i, i + 3)); i += 3; continue
                }
                if i + 3 < n, bytes[i + 2] == 0, bytes[i + 3] == 1 {
                    starts.append((i, i + 4)); i += 4; continue
                }
            }
            i += 1
        }
        return starts.indices.compactMap { index in
            var end = index + 1 < starts.count ? starts[index + 1].header : n
            // Trailing zero bytes belong to the next start code, not to this unit.
            while end > starts[index].payload, bytes[end - 1] == 0 { end -= 1 }
            return end > starts[index].payload ? starts[index].payload..<end : nil
        }
    }

    static func type(of first: UInt8) -> UInt8 { first & 0x1F }
}

/// Hardware H.264 decoding with VideoToolbox, into NV12 pixel buffers that both the screen and the
/// subtitle reader use. Synchronous: one access unit in, at most one picture out.
/// Not thread-safe: use from chiaki's video thread only.
nonisolated final class H264Decoder {
    enum Failure: Error, Equatable {
        case noParameters, formatFailed(OSStatus), sessionFailed(OSStatus), decodeFailed(OSStatus)
        /// The system took the decoder away, as it may when the app leaves the screen. The next buffer gets a
        /// new one, which can only begin with a key frame.
        case sessionLost
    }

    private var sps: [UInt8]?
    private var pps: [UInt8]?
    private var format: CMVideoFormatDescription?
    private var session: VTDecompressionSession?
    private var lastPicture: CVPixelBuffer?

    deinit { invalidate() }

    /// Decodes one buffer from chiaki. Parameter sets update the decoder; picture data produces a frame.
    /// - Returns: the decoded picture, or `nil` when the buffer held only parameter sets.
    func decode(_ bytes: UnsafeBufferPointer<UInt8>) throws -> CVPixelBuffer? {
        var picture: [UInt8] = []
        var parametersChanged = false
        for range in AnnexB.units(bytes) {
            let unit = Array(bytes[range])
            switch AnnexB.type(of: unit[0]) {
            case 7:
                if unit != sps { sps = unit; parametersChanged = true }
            case 8:
                if unit != pps { pps = unit; parametersChanged = true }
            case 9:
                continue // access unit delimiter: not needed by VideoToolbox
            default:
                var length = UInt32(unit.count).bigEndian
                withUnsafeBytes(of: &length) { picture.append(contentsOf: $0) }
                picture.append(contentsOf: unit)
            }
        }
        if parametersChanged || session == nil { try rebuild() }
        guard !picture.isEmpty else { return nil }
        return try decodePicture(picture)
    }

    static func isLost(_ status: OSStatus) -> Bool {
        status == kVTInvalidSessionErr || status == kVTVideoDecoderMalfunctionErr
    }

    func invalidate() {
        if let session {
            VTDecompressionSessionWaitForAsynchronousFrames(session)
            VTDecompressionSessionInvalidate(session)
        }
        session = nil
    }

    private func rebuild() throws {
        guard let sps, let pps else { throw Failure.noParameters }
        var newFormat: CMVideoFormatDescription?
        let status = sps.withUnsafeBufferPointer { spsBuffer in
            pps.withUnsafeBufferPointer { ppsBuffer in
                let pointers = [spsBuffer.baseAddress!, ppsBuffer.baseAddress!]
                let sizes = [sps.count, pps.count]
                return CMVideoFormatDescriptionCreateFromH264ParameterSets(
                    allocator: nil, parameterSetCount: 2, parameterSetPointers: pointers,
                    parameterSetSizes: sizes, nalUnitHeaderLength: 4, formatDescriptionOut: &newFormat
                )
            }
        }
        guard status == noErr, let newFormat else { throw Failure.formatFailed(status) }
        if let session, let format, CMFormatDescriptionEqual(format, otherFormatDescription: newFormat) {
            _ = session
            return
        }
        invalidate()
        format = newFormat
        let attributes: [CFString: Any] = [
            kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
            kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary,
            kCVPixelBufferMetalCompatibilityKey: true,
        ]
        var newSession: VTDecompressionSession?
        let created = VTDecompressionSessionCreate(
            allocator: nil, formatDescription: newFormat, decoderSpecification: nil,
            imageBufferAttributes: attributes as CFDictionary, outputCallback: nil, decompressionSessionOut: &newSession
        )
        guard created == noErr, let newSession else { throw Failure.sessionFailed(created) }
        VTSessionSetProperty(newSession, key: kVTDecompressionPropertyKey_RealTime, value: kCFBooleanTrue)
        session = newSession
    }

    private func decodePicture(_ data: [UInt8]) throws -> CVPixelBuffer? {
        guard let session, let format else { throw Failure.noParameters }
        var block: CMBlockBuffer?
        guard CMBlockBufferCreateWithMemoryBlock(
            allocator: nil, memoryBlock: nil, blockLength: data.count, blockAllocator: nil, customBlockSource: nil,
            offsetToData: 0, dataLength: data.count, flags: 0, blockBufferOut: &block
        ) == noErr, let block else { throw Failure.decodeFailed(-1) }
        _ = data.withUnsafeBytes { CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: block, offsetIntoDestination: 0, dataLength: data.count) }
        var sample: CMSampleBuffer?
        var size = data.count
        guard CMSampleBufferCreateReady(
            allocator: nil, dataBuffer: block, formatDescription: format, sampleCount: 1, sampleTimingEntryCount: 0,
            sampleTimingArray: nil, sampleSizeEntryCount: 1, sampleSizeArray: &size, sampleBufferOut: &sample
        ) == noErr, let sample else { throw Failure.decodeFailed(-2) }

        /// Without the asynchronous flag the handler runs before the call returns.
        final class Result: @unchecked Sendable {
            var status: OSStatus = noErr
            var image: CVPixelBuffer?
        }
        let result = Result()
        let status = VTDecompressionSessionDecodeFrame(session, sampleBuffer: sample, flags: [], infoFlagsOut: nil) { status, _, image, _, _ in
            result.status = status
            result.image = image
        }
        if Self.isLost(status) || Self.isLost(result.status) {
            invalidate()
            throw Failure.sessionLost
        }
        guard status == noErr, result.status == noErr else { throw Failure.decodeFailed(status != noErr ? status : result.status) }
        if let image = result.image { lastPicture = image }
        return result.image
    }
}

#endif
