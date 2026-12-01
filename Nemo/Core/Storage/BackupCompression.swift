import Foundation
import Compression

/// 备份数据压缩异常
public enum BackupCompressionError: LocalizedError, Sendable {
    case invalidUtf8Encoding
    case invalidBase64
    case invalidGzipHeader(String)
    case compressionFailed
    case decompressionFailed(String)
    case crcMismatch

    public var errorDescription: String? {
        switch self {
        case .invalidUtf8Encoding:
            return "文本编码转换失败"
        case .invalidBase64:
            return "Base64 解码失败，请检查数据格式是否正确"
        case .invalidGzipHeader(let detail):
            return "不是有效的 GZIP 格式数据：\(detail)"
        case .compressionFailed:
            return "数据压缩失败"
        case .decompressionFailed(let detail):
            return "数据解压失败：\(detail)"
        case .crcMismatch:
            return "压缩数据校验和不匹配，文件可能已损坏"
        }
    }
}

/// 备份数据 GZIP + Base64 压缩与解压工具（兼容 RFC 1952 与标准 Base64 无换行编码）
public enum BackupCompression {

    /// 将原始字符串压缩为 Base64(GZIP(UTF-8)) 字符串
    public static func compress(_ rawString: String) throws -> String {
        guard let rawData = rawString.data(using: .utf8) else {
            throw BackupCompressionError.invalidUtf8Encoding
        }
        let gzipData = try gzipCompress(rawData)
        return gzipData.base64EncodedString()
    }

    /// 将 Base64(GZIP(UTF-8)) 字符串解压为原始字符串
    public static func decompress(_ compressedData: String) throws -> String {
        let trimmed = compressedData.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let gzipData = Data(base64Encoded: trimmed, options: .ignoreUnknownCharacters) else {
            throw BackupCompressionError.invalidBase64
        }

        return try decompressGzipData(gzipData)
    }

    /// 将原始 RFC 1952 GZIP 二进制数据直接解压为 UTF-8 字符串
    public static func decompressGzipData(_ gzipData: Data) throws -> String {
        let decompressedData = try gzipDecompress(gzipData)
        guard let result = String(data: decompressedData, encoding: .utf8) else {
            throw BackupCompressionError.invalidUtf8Encoding
        }
        return result
    }

    /// 检测二进制字节流是否直接以 RFC 1952 GZIP 魔数开头
    public static func isRawGzipBytes(_ data: Data) -> Bool {
        guard data.count >= 2 else { return false }
        return data[data.startIndex] == 0x1F && data[data.index(after: data.startIndex)] == 0x8B
    }

    /// 检测字符串是否为 Base64 编码的 GZIP 压缩载荷
    public static func isCompressed(_ data: String) -> Bool {
        let trimmed = data.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }

        // 快速检查是否存在非 Base64 空白外字符
        let compact = trimmed.filter { !$0.isWhitespace && !$0.isNewline }
        guard !compact.isEmpty else { return false }
        let isValidBase64Chars = compact.unicodeScalars.allSatisfy { scalar in
            let v = scalar.value
            return (0x41...0x5A).contains(v) || // A-Z
                (0x61...0x7A).contains(v) ||    // a-z
                (0x30...0x39).contains(v) ||    // 0-9
                v == 0x2B ||                    // +
                v == 0x2F ||                    // /
                v == 0x3D                       // =
        }
        guard isValidBase64Chars, let decoded = Data(base64Encoded: compact), decoded.count >= 2 else {
            return false
        }
        return decoded[0] == 0x1F && decoded[1] == 0x8B
    }

    // MARK: - RFC 1952 GZIP 封装与解封

    private static func gzipCompress(_ data: Data) throws -> Data {
        let deflatePayload = try processDeflateStream(data, operation: COMPRESSION_STREAM_ENCODE)

        var output = Data(capacity: 10 + deflatePayload.count + 8)
        // RFC 1952 10 字节标准头部: ID1, ID2, CM=8(deflate), FLG=0, MTIME=0(4B), XFL=0, OS=3(Unix)
        output.append(contentsOf: [0x1F, 0x8B, 0x08, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x03])
        output.append(deflatePayload)

        let crc = ieeeCRC32(data)
        let isize = UInt32(truncatingIfNeeded: data.count)
        appendLittleEndian(crc, to: &output)
        appendLittleEndian(isize, to: &output)
        return output
    }

    private static func gzipDecompress(_ gzipData: Data) throws -> Data {
        guard gzipData.count >= 18 else {
            throw BackupCompressionError.invalidGzipHeader("压缩数据长度不足 (\(gzipData.count) 字节)")
        }

        let bytes = [UInt8](gzipData)
        guard bytes[0] == 0x1F && bytes[1] == 0x8B else {
            throw BackupCompressionError.invalidGzipHeader(
                String(format: "魔数不匹配 [0x%02x, 0x%02x]", bytes[0], bytes[1])
            )
        }
        guard bytes[2] == 0x08 else {
            throw BackupCompressionError.invalidGzipHeader("不支持的压缩方法 \(bytes[2])")
        }

        let flags = bytes[3]
        var offset = 10

        // FEXTRA (bit 2)
        if (flags & 0x04) != 0 {
            guard offset + 2 <= bytes.count - 8 else {
                throw BackupCompressionError.invalidGzipHeader("FEXTRA 头越界")
            }
            let extraLen = Int(bytes[offset]) | (Int(bytes[offset + 1]) << 8)
            offset += 2 + extraLen
        }

        // FNAME (bit 3): 以 0x00 结尾
        if (flags & 0x08) != 0 {
            while offset < bytes.count - 8 && bytes[offset] != 0 {
                offset += 1
            }
            offset += 1
        }

        // FCOMMENT (bit 4): 以 0x00 结尾
        if (flags & 0x10) != 0 {
            while offset < bytes.count - 8 && bytes[offset] != 0 {
                offset += 1
            }
            offset += 1
        }

        // FHCRC (bit 1): 2 字节头校验
        if (flags & 0x02) != 0 {
            offset += 2
        }

        let trailerStart = bytes.count - 8
        guard offset <= trailerStart else {
            throw BackupCompressionError.invalidGzipHeader("GZIP 载荷边界异常")
        }

        let deflateSlice = gzipData.subdata(in: offset..<trailerStart)
        let decompressed = try processDeflateStream(deflateSlice, operation: COMPRESSION_STREAM_DECODE)

        let expectedCrc = readLittleEndianUInt32(bytes, offset: trailerStart)
        let expectedSize = readLittleEndianUInt32(bytes, offset: trailerStart + 4)

        let actualCrc = ieeeCRC32(decompressed)
        let actualSize = UInt32(truncatingIfNeeded: decompressed.count)
        guard actualCrc == expectedCrc && actualSize == expectedSize else {
            throw BackupCompressionError.crcMismatch
        }

        return decompressed
    }

    private static func processDeflateStream(
        _ input: Data,
        operation: compression_stream_operation
    ) throws -> Data {
        if input.isEmpty && operation == COMPRESSION_STREAM_ENCODE {
            // 空字节流的 raw deflate 结果
            var emptyStream = compression_stream(
                dst_ptr: UnsafeMutablePointer<UInt8>.allocate(capacity: 1),
                dst_size: 0,
                src_ptr: UnsafePointer<UInt8>(bitPattern: 1)!,
                src_size: 0,
                state: nil
            )
            let dummy = emptyStream.dst_ptr
            defer { dummy.deallocate() }
            guard compression_stream_init(&emptyStream, operation, COMPRESSION_ZLIB) == COMPRESSION_STATUS_OK else {
                throw BackupCompressionError.compressionFailed
            }
            defer { compression_stream_destroy(&emptyStream) }

            let bufferSize = 64
            let dstBuffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
            defer { dstBuffer.deallocate() }
            emptyStream.dst_ptr = dstBuffer
            emptyStream.dst_size = bufferSize

            let status = compression_stream_process(&emptyStream, Int32(COMPRESSION_STREAM_FINALIZE.rawValue))
            guard status == COMPRESSION_STATUS_END else {
                throw BackupCompressionError.compressionFailed
            }
            return Data(bytes: dstBuffer, count: bufferSize - emptyStream.dst_size)
        }

        return try input.withUnsafeBytes { rawBuffer in
            let chunkSize = 32 * 1024
            let dstBuffer = UnsafeMutablePointer<UInt8>.allocate(capacity: chunkSize)
            defer { dstBuffer.deallocate() }

            guard let srcBase = rawBuffer.bindMemory(to: UInt8.self).baseAddress else {
                throw BackupCompressionError.decompressionFailed("空输入指针")
            }

            var stream = compression_stream(
                dst_ptr: dstBuffer,
                dst_size: 0,
                src_ptr: srcBase,
                src_size: 0,
                state: nil
            )

            guard compression_stream_init(&stream, operation, COMPRESSION_ZLIB) == COMPRESSION_STATUS_OK else {
                if operation == COMPRESSION_STREAM_ENCODE {
                    throw BackupCompressionError.compressionFailed
                } else {
                    throw BackupCompressionError.decompressionFailed("无法初始化解压流")
                }
            }
            defer { compression_stream_destroy(&stream) }

            // 必须在 compression_stream_init 之后设置缓冲区指针与大小
            stream.src_ptr = srcBase
            stream.src_size = input.count
            stream.dst_ptr = dstBuffer
            stream.dst_size = chunkSize

            var output = Data()
            var status: compression_status = COMPRESSION_STATUS_OK

            repeat {
                let flags = stream.src_size == 0 ? Int32(COMPRESSION_STREAM_FINALIZE.rawValue) : 0
                status = compression_stream_process(&stream, flags)

                let produced = chunkSize - stream.dst_size
                if produced > 0 {
                    output.append(dstBuffer, count: produced)
                    stream.dst_ptr = dstBuffer
                    stream.dst_size = chunkSize
                }

                if status == COMPRESSION_STATUS_ERROR {
                    if operation == COMPRESSION_STREAM_ENCODE {
                        throw BackupCompressionError.compressionFailed
                    } else {
                        throw BackupCompressionError.decompressionFailed("流解码错误")
                    }
                }
            } while status == COMPRESSION_STATUS_OK

            return output
        }
    }

    // MARK: - IEEE 802.3 CRC32

    private static let crcTable: [UInt32] = {
        (0..<256).map { index -> UInt32 in
            var c = UInt32(index)
            for _ in 0..<8 {
                if (c & 1) != 0 {
                    c = 0xEDB88320 ^ (c >> 1)
                } else {
                    c = c >> 1
                }
            }
            return c
        }
    }()

    private static func ieeeCRC32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFFFFFF
        for byte in data {
            let idx = Int((crc ^ UInt32(byte)) & 0xFF)
            crc = crcTable[idx] ^ (crc >> 8)
        }
        return crc ^ 0xFFFFFFFF
    }

    private static func appendLittleEndian(_ value: UInt32, to data: inout Data) {
        var le = value.littleEndian
        withUnsafeBytes(of: &le) { bytes in
            data.append(contentsOf: bytes)
        }
    }

    private static func readLittleEndianUInt32(_ bytes: [UInt8], offset: Int) -> UInt32 {
        UInt32(bytes[offset])
            | (UInt32(bytes[offset + 1]) << 8)
            | (UInt32(bytes[offset + 2]) << 16)
            | (UInt32(bytes[offset + 3]) << 24)
    }
}
