import Foundation

/// Splits a UTF-8 byte stream into lines at LF only (a CR before the LF is removed).
///
/// Foundation's `AsyncLineSequence` (`bytes.lines`) also splits at CR, VT, FF, NEL (U+0085),
/// LINE SEPARATOR (U+2028) and PARAGRAPH SEPARATOR (U+2029). JSON permits the last three
/// unescaped inside strings, and Node (Claude Code) and Rust (Codex) emit them raw, so
/// `bytes.lines` cuts a JSONL event or SSE `data:` line in two when the text contains one of
/// them. Both halves are then invalid JSON and that part of the text is lost.
nonisolated struct LineSplitter: Sendable {
    private var buffer: [UInt8] = []

    /// Adds bytes and returns every line they complete.
    mutating func push(_ bytes: some Sequence<UInt8>) -> [String] {
        var lines: [String] = []
        for byte in bytes {
            if byte == 0x0A {
                lines.append(takeLine())
            } else {
                buffer.append(byte)
            }
        }
        return lines
    }

    /// Adds one byte; returns the line it completes, if any.
    mutating func push(_ byte: UInt8) -> String? {
        guard byte == 0x0A else {
            buffer.append(byte)
            return nil
        }
        return takeLine()
    }

    /// The last line if the stream did not end with LF.
    mutating func finish() -> String? {
        buffer.isEmpty ? nil : takeLine()
    }

    private mutating func takeLine() -> String {
        if buffer.last == 0x0D { buffer.removeLast() }
        defer { buffer.removeAll(keepingCapacity: true) }
        return String(decoding: buffer, as: UTF8.self)
    }
}

/// `bytes.lines` with LF-only line breaks. See `LineSplitter`.
nonisolated struct JSONLines<Base: AsyncSequence>: AsyncSequence where Base.Element == UInt8 {
    typealias Element = String
    let base: Base

    struct AsyncIterator: AsyncIteratorProtocol {
        var base: Base.AsyncIterator
        var splitter = LineSplitter()
        var finished = false

        mutating func next() async throws -> String? {
            try await next(isolation: #isolation)
        }

        mutating func next(isolation actor: isolated (any Actor)?) async throws -> String? {
            while !finished {
                guard let byte = try await base.next(isolation: actor) else {
                    finished = true
                    return splitter.finish()
                }
                if let line = splitter.push(byte) { return line }
            }
            return nil
        }
    }

    func makeAsyncIterator() -> AsyncIterator {
        AsyncIterator(base: base.makeAsyncIterator())
    }
}

nonisolated extension AsyncSequence where Element == UInt8 {
    /// Lines separated by LF (or CRLF) only. Use this instead of `lines` for JSONL and SSE.
    var jsonLines: JSONLines<Self> { JSONLines(base: self) }
}
