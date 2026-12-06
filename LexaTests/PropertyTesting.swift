import Foundation
import Testing

// A small property-based testing helper. Lexa has no third-party dependencies, so this file
// gives the minimum: a seeded random source, input generators, and `forAll`.
//
// Each run uses a new random seed. When a property fails, the issue shows the seed and the input.
// To run the same inputs again, type: TEST_RUNNER_LEXA_PBT_SEED=<seed> make test
// (xcodebuild removes the TEST_RUNNER_ prefix and gives LEXA_PBT_SEED to the tests).

/// SplitMix64: a small, fast random source that gives the same values for the same seed.
nonisolated struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// Makes random inputs. `size` starts at 1 and increases during a run,
/// so the first input that fails is usually a small one.
nonisolated struct Gen {
    var rng: SplitMix64
    var size: Int

    mutating func int(_ range: ClosedRange<Int>) -> Int {
        Int.random(in: range, using: &rng)
    }

    mutating func double(_ range: Range<Double>) -> Double {
        Double.random(in: range, using: &rng)
    }

    mutating func bool(_ probability: Double = 0.5) -> Bool {
        Double.random(in: 0..<1, using: &rng) < probability
    }

    mutating func pick<T>(_ items: [T]) -> T {
        precondition(!items.isEmpty)
        return items[int(0...(items.count - 1))]
    }

    /// A count from 0 to `size` (or to `limit`, if it is smaller).
    mutating func count(limit: Int = .max) -> Int {
        int(0...max(0, min(size, limit)))
    }

    mutating func array<T>(count: Int, _ element: (inout Gen) -> T) -> [T] {
        var result: [T] = []
        result.reserveCapacity(count)
        for _ in 0..<count { result.append(element(&self)) }
        return result
    }

    mutating func array<T>(limit: Int = .max, _ element: (inout Gen) -> T) -> [T] {
        array(count: count(limit: limit), element)
    }

    mutating func string(_ pieces: [String], limit: Int = .max) -> String {
        array(limit: limit) { $0.pick(pieces) }.joined()
    }

    mutating func shuffled<T>(_ items: [T]) -> [T] {
        items.shuffled(using: &rng)
    }

    /// A random subset of `items`, in the same order.
    mutating func subset<T>(_ items: [T]) -> [T] {
        items.filter { _ in bool() }
    }
}

nonisolated enum PropertyTesting {
    static let defaultIterations = 250
    static let maxSize = 40

    static func makeSeed() -> UInt64 {
        if let text = ProcessInfo.processInfo.environment["LEXA_PBT_SEED"], let seed = UInt64(text) {
            return seed
        }
        return UInt64.random(in: 0...UInt64.max)
    }
}

/// Runs `property` on `iterations` random inputs from `generate`.
/// The test records one issue (with the seed and the input) at the first input that fails.
nonisolated func forAll<Value>(
    iterations: Int = PropertyTesting.defaultIterations,
    _ generate: (inout Gen) -> Value,
    sourceLocation: SourceLocation = #_sourceLocation,
    _ property: (Value) throws -> Bool
) rethrows {
    let seed = PropertyTesting.makeSeed()
    var gen = Gen(rng: SplitMix64(seed: seed), size: 1)
    for index in 0..<iterations {
        gen.size = 1 + index * PropertyTesting.maxSize / max(iterations - 1, 1)
        let value = generate(&gen)
        if try !property(value) {
            Issue.record(
                """
                Property failed at input \(index + 1) of \(iterations) (seed \(seed)).
                Input: \(String(reflecting: value))
                To use the same inputs again, type: TEST_RUNNER_LEXA_PBT_SEED=\(seed) make test
                """,
                sourceLocation: sourceLocation
            )
            return
        }
    }
}
