/*
 * Unless explicitly stated otherwise all files in this repository are licensed under the Apache License Version 2.0.
 * This product includes software developed at Datadog (https://www.datadoghq.com/).
 * Copyright 2020-Present Datadog, Inc.
 */

import Foundation
@preconcurrency internal import EventsExporter

/// Duration-based retry counts configured by the user, used by Dynamic ATR and EFD
/// in place of the retry timetable from the backend.
///
/// Values are for the `< 5s`, `< 10s`, `< 30s`, `< 5m` and `>= 5m` buckets.
/// Thresholds are strict upper bounds, the same way the backend retry timetable works.
struct RetryBuckets: Equatable {
    static let allowedRange: ClosedRange<UInt> = 1...20

    var under5s: UInt
    var under10s: UInt
    var under30s: UInt
    var under5m: UInt
    var over5m: UInt

    init(_ under5s: UInt, _ under10s: UInt, _ under30s: UInt, _ under5m: UInt, _ over5m: UInt) {
        self.under5s = under5s
        self.under10s = under10s
        self.under30s = under30s
        self.under5m = under5m
        self.over5m = over5m
    }

    /// Retry timetable with the same buckets. The last bucket has no upper bound,
    /// so every duration gets a retry count.
    var timeTable: TracerSettings.EFD.TimeTable {
        .init(times: [(time: 5, count: under5s),
                      (time: 10, count: under10s),
                      (time: 30, count: under30s),
                      (time: 300, count: under5m),
                      (time: .infinity, count: over5m)])
    }
}

extension RetryBuckets: EnvironmentValue {
    /// Parses five comma-separated integers in `allowedRange`.
    init?(configValue: String) {
        guard let values = [UInt](configValue: configValue), values.count == 5,
              values.allSatisfy({ Self.allowedRange.contains($0) })
        else { return nil }
        self.init(values[0], values[1], values[2], values[3], values[4])
    }
}

extension RetryBuckets: CustomDebugStringConvertible {
    var debugDescription: String {
        "\(under5s),\(under10s),\(under30s),\(under5m),\(over5m)"
    }
}
