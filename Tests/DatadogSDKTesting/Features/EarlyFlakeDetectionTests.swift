/*
 * Unless explicitly stated otherwise all files in this repository are licensed under the Apache License Version 2.0.
 * This product includes software developed at Datadog (https://www.datadoghq.com/).
 * Copyright 2020-Present Datadog, Inc.
 */

@testable import DatadogSDKTesting
@testable import EventsExporter
import OpenTelemetryApi
import OpenTelemetrySdk
import CodeCoverage
import XCTest

final class EarlyFlakeDetectionLogicTests: XCTestCase {
    func testNonRetriableStillDiscoversNewTestWithoutRetryingOrSuppressingIt() async throws {
        let (runner, efd) = efdAndAtrRunner(known: [], tests: [
            "newTest": .fail("Blocking failure", duration: 0.1, tags: .init(retriable: false))
        ])
        let tests = try await extractTests(runner.run())
        let test = try XCTUnwrap(tests["newTest"])
        XCTAssertEqual(test.runs.count, 1)
        XCTAssertFalse(test.isSucceeded)
        XCTAssertEqual(test.runs.first?.xcStatus, .fail)
        XCTAssertEqual(test.runs.first?.tags[DDTestTags.testIsNew], "true")
        XCTAssertEqual(test.runs.first?.tags[DDTestManagementTags.testNoAutoRetry], "true")
        XCTAssertNil(test.runs.first?.tags[DDEfdTags.testIsRetry])
        XCTAssertNil(test.runs.first?.tags[DDTestTags.testFailureSuppressionReason])
        XCTAssertEqual(efd.testCounters.newTests, 1)
    }

    func testEfdRetriesNewTest() async throws {
        let (runner, efd) = efdRunner(known: [],
                                      tests: ["newTest": .fail(first: 4, 1.0)])
        let tests = try await extractTests(runner.run())
        XCTAssertNotNil(tests["newTest"])
        XCTAssertEqual(tests["newTest"]?.runs.count, 5)
        XCTAssertEqual(tests["newTest"]?.runs.filter { $0.status == .fail }.count, 4)
        XCTAssertEqual(tests["newTest"]?.runs.filter { $0.xcStatus == .pass }.count, 5)
        XCTAssertEqual(tests["newTest"]?.runs.filter { $0.tags[DDTestTags.testIsNew] == "true" }.count, 5)
        XCTAssertEqual(tests["newTest"]?.isSucceeded, true)
        XCTAssertEqual(efd.testCounters.newTests, 1)
        XCTAssertEqual(efd.testCounters.knownTests, 1)

        XCTAssertNil(tests["newTest"]?.runs.first?.tags[DDEfdTags.testIsRetry])
        XCTAssertNil(tests["newTest"]?.runs.first?.tags[DDEfdTags.testRetryReason])
        XCTAssertEqual(tests["newTest"]?.runs.filter { $0.tags[DDEfdTags.testIsRetry] == "true" }.count, 4)
        XCTAssertEqual(tests["newTest"]?.runs.filter { $0.tags[DDEfdTags.testRetryReason] == DDTagValues.retryReasonEarlyFlakeDetection }.count, 4)
        XCTAssertNil(tests["newTest"]?.runs.last?.tags[DDTestTags.testHasFailedAllRetries])
        XCTAssertEqual(tests["newTest"]?.runs.filter { $0.tags[DDTestTags.testFinalStatus] != nil }.count, 1)
        XCTAssertEqual(tests["newTest"]?.runs.last?.tags[DDTestTags.testFinalStatus], DDTagValues.statusPass)
    }
    
    func testEfdRetriesNewSuccessTest() async throws {
        let (runner, efd) = efdRunner(known: [],
                                      tests: ["newTest": .pass(1.0)])
        
        let tests = try await extractTests(runner.run())
        XCTAssertNotNil(tests["newTest"])
        XCTAssertEqual(tests["newTest"]?.runs.count, 10)
        XCTAssertEqual(tests["newTest"]?.runs.filter { $0.status == .pass }.count, 10)
        XCTAssertEqual(tests["newTest"]?.runs.filter { $0.xcStatus == .pass }.count, 10)
        XCTAssertEqual(tests["newTest"]?.runs.filter { $0.tags[DDTestTags.testIsNew] == "true" }.count, 10)
        XCTAssertEqual(tests["newTest"]?.isSucceeded, true)
        XCTAssertEqual(efd.testCounters.newTests, 1)
        XCTAssertEqual(efd.testCounters.knownTests, 1)
        
        XCTAssertNil(tests["newTest"]?.runs.first?.tags[DDEfdTags.testIsRetry])
        XCTAssertNil(tests["newTest"]?.runs.first?.tags[DDEfdTags.testRetryReason])
        XCTAssertEqual(tests["newTest"]?.runs.filter { $0.tags[DDEfdTags.testIsRetry] == "true" }.count, 9)
        XCTAssertEqual(tests["newTest"]?.runs.filter { $0.tags[DDEfdTags.testRetryReason] == DDTagValues.retryReasonEarlyFlakeDetection }.count, 9)
        XCTAssertNil(tests["newTest"]?.runs.last?.tags[DDTestTags.testHasFailedAllRetries])
        XCTAssertEqual(tests["newTest"]?.runs.filter { $0.tags[DDTestTags.testFinalStatus] != nil }.count, 1)
        XCTAssertEqual(tests["newTest"]?.runs.last?.tags[DDTestTags.testFinalStatus], DDTagValues.statusPass)
    }
    
    func testEfdRetriesNewFailureTest() async throws {
        let (runner, efd) = efdRunner(known: [],
                                      tests: ["newTest": .fail("should fail", duration: 1.0)])
        
        let tests = try await extractTests(runner.run())
        XCTAssertNotNil(tests["newTest"])
        XCTAssertEqual(tests["newTest"]?.runs.count, 10)
        XCTAssertEqual(tests["newTest"]?.runs.filter { $0.status == .fail }.count, 10)
        XCTAssertEqual(tests["newTest"]?.runs.filter { $0.xcStatus == .fail }.count, 1)
        XCTAssertEqual(tests["newTest"]?.runs.filter { $0.tags[DDTestTags.testIsNew] == "true" }.count, 10)
        XCTAssertEqual(tests["newTest"]?.isSucceeded, false)
        XCTAssertEqual(efd.testCounters.newTests, 1)
        XCTAssertEqual(efd.testCounters.knownTests, 1)
        
        XCTAssertNil(tests["newTest"]?.runs.first?.tags[DDEfdTags.testIsRetry])
        XCTAssertNil(tests["newTest"]?.runs.first?.tags[DDEfdTags.testRetryReason])
        XCTAssertEqual(tests["newTest"]?.runs.filter { $0.tags[DDEfdTags.testIsRetry] == "true" }.count, 9)
        XCTAssertEqual(tests["newTest"]?.runs.filter { $0.tags[DDEfdTags.testRetryReason] == DDTagValues.retryReasonEarlyFlakeDetection }.count, 9)
        XCTAssertEqual(tests["newTest"]?.runs.last?.tags[DDTestTags.testHasFailedAllRetries], "true")
        XCTAssertEqual(tests["newTest"]?.runs.filter { $0.tags[DDTestTags.testFinalStatus] != nil }.count, 1)
        XCTAssertEqual(tests["newTest"]?.runs.last?.tags[DDTestTags.testFinalStatus], DDTagValues.statusFail)
    }
    
    func testEfdDoesntRetryOldTest() async throws {
        let (runner, efd) = efdRunner(known: ["oldTest"],
                                      tests: ["oldTest": .fail("Should fail")])
        
        let tests = try await extractTests(runner.run())
        
        XCTAssertNotNil(tests["oldTest"])
        XCTAssertEqual(tests["oldTest"]?.runs.count, 1)
        XCTAssertEqual(tests["oldTest"]?.runs.filter { $0.status == .fail }.count, 1)
        XCTAssertEqual(tests["oldTest"]?.runs.filter { $0.xcStatus == .fail }.count, 1)
        XCTAssertEqual(tests["oldTest"]?.runs.filter { $0.tags[DDTestTags.testIsNew] == nil }.count, 1)
        XCTAssertEqual(tests["oldTest"]?.isSucceeded, false)
        XCTAssertEqual(efd.testCounters.newTests, 0)
        XCTAssertEqual(efd.testCounters.knownTests, 1)
        
        XCTAssertNil(tests["oldTest"]?.runs.first?.tags[DDEfdTags.testIsRetry])
        XCTAssertNil(tests["oldTest"]?.runs.first?.tags[DDEfdTags.testRetryReason])
        
        XCTAssertEqual(tests["oldTest"]?.runs.filter { $0.tags[DDTestTags.testFinalStatus] != nil }.count, 1)
        XCTAssertEqual(tests["oldTest"]?.runs.last?.tags[DDTestTags.testFinalStatus], DDTagValues.statusFail)
    }
    
    // EFD + ATR
    func testAtrWorksWithEFDForOldTest() async throws {
        let (runner, efd) = efdAndAtrRunner(known: ["oldTest"],
                                            tests: ["oldTest": .fail(first: 3, 1.0)])
        
        let tests = try await extractTests(runner.run())
        
        XCTAssertNotNil(tests["oldTest"])
        XCTAssertEqual(tests["oldTest"]?.runs.count, 4)
        XCTAssertEqual(tests["oldTest"]?.runs.filter { $0.status == .fail }.count, 3)
        XCTAssertEqual(tests["oldTest"]?.runs.filter { $0.xcStatus == .pass }.count, 4)
        XCTAssertEqual(tests["oldTest"]?.runs.filter { $0.tags[DDTestTags.testIsNew] == nil }.count, 4)
        XCTAssertEqual(tests["oldTest"]?.isSucceeded, true)
        XCTAssertEqual(efd.testCounters.newTests, 0)
        XCTAssertEqual(efd.testCounters.knownTests, 1)
        
        XCTAssertNil(tests["oldTest"]?.runs.first?.tags[DDEfdTags.testIsRetry])
        XCTAssertNil(tests["oldTest"]?.runs.first?.tags[DDEfdTags.testRetryReason])
        XCTAssertEqual(tests["oldTest"]?.runs.filter { $0.tags[DDEfdTags.testIsRetry] == "true" }.count, 3)
        XCTAssertEqual(tests["oldTest"]?.runs.filter { $0.tags[DDEfdTags.testRetryReason] == DDTagValues.retryReasonAutoTestRetry }.count, 3)
        XCTAssertEqual(tests["oldTest"]?.runs.filter { $0.tags[DDTestTags.testFinalStatus] != nil }.count, 1)
        XCTAssertEqual(tests["oldTest"]?.runs.last?.tags[DDTestTags.testFinalStatus], DDTagValues.statusPass)
    }
    
    func testEFDDisablesATRForNewTest() async throws {
        let (runner, efd) = efdAndAtrRunner(known: ["oldTest"],
                                            tests: ["newTest": .fail(first: 5, 1.0),
                                                    "oldTest": .fail(first: 3, 1.0)])
        
        let tests = try await extractTests(runner.run())
        
        XCTAssertNotNil(tests["oldTest"])
        XCTAssertEqual(tests["oldTest"]?.runs.count, 4)
        XCTAssertEqual(tests["oldTest"]?.runs.filter { $0.status == .fail }.count, 3)
        XCTAssertEqual(tests["oldTest"]?.runs.filter { $0.xcStatus == .pass }.count, 4)
        XCTAssertEqual(tests["oldTest"]?.runs.filter { $0.tags[DDTestTags.testIsNew] == nil }.count, 4)
        XCTAssertEqual(tests["oldTest"]?.isSucceeded, true)
        
        XCTAssertNil(tests["oldTest"]?.runs.first?.tags[DDEfdTags.testIsRetry])
        XCTAssertNil(tests["oldTest"]?.runs.first?.tags[DDEfdTags.testRetryReason])
        XCTAssertEqual(tests["oldTest"]?.runs.filter { $0.tags[DDEfdTags.testIsRetry] == "true" }.count, 3)
        XCTAssertEqual(tests["oldTest"]?.runs.filter { $0.tags[DDEfdTags.testRetryReason] == DDTagValues.retryReasonAutoTestRetry }.count, 3)
        XCTAssertEqual(tests["oldTest"]?.runs.filter { $0.tags[DDTestTags.testFinalStatus] != nil }.count, 1)
        XCTAssertEqual(tests["oldTest"]?.runs.last?.tags[DDTestTags.testFinalStatus], DDTagValues.statusPass)
        
        XCTAssertNotNil(tests["newTest"])
        XCTAssertEqual(tests["newTest"]?.runs.count, 6)
        XCTAssertEqual(tests["newTest"]?.runs.filter { $0.status == .fail }.count, 5)
        XCTAssertEqual(tests["newTest"]?.runs.filter { $0.xcStatus == .pass }.count, 6)
        XCTAssertEqual(tests["newTest"]?.runs.filter { $0.tags[DDTestTags.testIsNew] == "true" }.count, 6)
        XCTAssertEqual(tests["newTest"]?.isSucceeded, true)

        XCTAssertEqual(efd.testCounters.newTests, 1)
        XCTAssertEqual(efd.testCounters.knownTests, 2)

        XCTAssertNil(tests["newTest"]?.runs.first?.tags[DDEfdTags.testIsRetry])
        XCTAssertNil(tests["newTest"]?.runs.first?.tags[DDEfdTags.testRetryReason])
        XCTAssertEqual(tests["newTest"]?.runs.filter { $0.tags[DDEfdTags.testIsRetry] == "true" }.count, 5)
        XCTAssertEqual(tests["newTest"]?.runs.filter { $0.tags[DDEfdTags.testRetryReason] == DDTagValues.retryReasonEarlyFlakeDetection }.count, 5)
        XCTAssertNil(tests["newTest"]?.runs.last?.tags[DDTestTags.testHasFailedAllRetries])
        XCTAssertEqual(tests["newTest"]?.runs.filter { $0.tags[DDTestTags.testFinalStatus] != nil }.count, 1)
        XCTAssertEqual(tests["newTest"]?.runs.last?.tags[DDTestTags.testFinalStatus], DDTagValues.statusPass)
    }
    
    func testEfdChangesRetryCountForLongTest() async throws {
        // 31s falls into the "1m" bucket of the table below → 2 runs
        let (runner, efd) = efdRunner(known: [],
                                      tests: ["newTest": .failOddRuns(31.0)])
        let tests = try await extractTests(runner.run())
        XCTAssertNotNil(tests["newTest"])
        XCTAssertEqual(tests["newTest"]?.runs.count, 2)
        XCTAssertEqual(tests["newTest"]?.runs.filter { $0.status == .fail }.count, 1)
        XCTAssertEqual(tests["newTest"]?.runs.filter { $0.xcStatus == .pass }.count, 2)
        XCTAssertEqual(tests["newTest"]?.runs.filter { $0.tags[DDTestTags.testIsNew] == "true" }.count, 2)
        XCTAssertEqual(efd.testCounters.newTests, 1)
        XCTAssertEqual(efd.testCounters.knownTests, 1)
        XCTAssertEqual(tests["newTest"]?.isSucceeded, true)
        
        XCTAssertNil(tests["newTest"]?.runs.first?.tags[DDEfdTags.testIsRetry])
        XCTAssertNil(tests["newTest"]?.runs.first?.tags[DDEfdTags.testRetryReason])
        XCTAssertEqual(tests["newTest"]?.runs.filter { $0.tags[DDEfdTags.testIsRetry] == "true" }.count, 1)
        XCTAssertEqual(tests["newTest"]?.runs.filter { $0.tags[DDEfdTags.testRetryReason] == DDTagValues.retryReasonEarlyFlakeDetection }.count, 1)
        XCTAssertEqual(tests["newTest"]?.runs.filter { $0.tags[DDTestTags.testFinalStatus] != nil }.count, 1)
        XCTAssertEqual(tests["newTest"]?.runs.last?.tags[DDTestTags.testFinalStatus], DDTagValues.statusPass)
    }
    
    func testEfdUsesLastBucketOfTheTimeTable() async throws {
        // 61s falls into the "5m" bucket of the table below → 1 run, no retries
        let (runner, efd) = efdRunner(known: [],
                                      tests: ["newTest": .failOddRuns(61.0)])
        let tests = try await extractTests(runner.run())
        XCTAssertNotNil(tests["newTest"])
        XCTAssertEqual(tests["newTest"]?.runs.count, 1)
        XCTAssertEqual(tests["newTest"]?.runs.filter { $0.status == .fail }.count, 1)
        XCTAssertEqual(tests["newTest"]?.isSucceeded, false)
        XCTAssertEqual(efd.testCounters.newTests, 1)
        // The test isn't slower than the whole table, so EFD isn't aborted for it
        XCTAssertNil(tests["newTest"]?.runs.first?.tags[DDEfdTags.testEfdAbortReason])
        XCTAssertNil(tests["newTest"]?.runs.first?.tags[DDEfdTags.testIsRetry])
        XCTAssertEqual(tests["newTest"]?.runs.last?.tags[DDTestTags.testFinalStatus], DDTagValues.statusFail)
    }

    func testEfdChangesRetryCountForLongLongTest() async throws {
        let (runner, efd) = efdRunner(known: [],
                                      tests: ["newTest": .failOddRuns(700.0)])
        let tests = try await extractTests(runner.run())
        XCTAssertNotNil(tests["newTest"])
        XCTAssertEqual(tests["newTest"]?.runs.count, 1)
        XCTAssertEqual(tests["newTest"]?.runs.filter { $0.status == .fail }.count, 1)
        XCTAssertEqual(tests["newTest"]?.runs.filter { $0.xcStatus == .pass }.count, 0)
        XCTAssertEqual(tests["newTest"]?.runs.filter { $0.tags[DDTestTags.testIsNew] == "true" }.count, 1)
        XCTAssertEqual(tests["newTest"]?.isSucceeded, false)
        XCTAssertEqual(efd.testCounters.newTests, 1)
        XCTAssertEqual(efd.testCounters.knownTests, 1)
        
        XCTAssertNil(tests["newTest"]?.runs.first?.tags[DDEfdTags.testIsRetry])
        XCTAssertNil(tests["newTest"]?.runs.first?.tags[DDEfdTags.testRetryReason])
        XCTAssertEqual(tests["newTest"]?.runs.filter { $0.tags[DDTestTags.testFinalStatus] != nil }.count, 1)
        XCTAssertEqual(tests["newTest"]?.runs.last?.tags[DDTestTags.testFinalStatus], DDTagValues.statusFail)
    }
    
    func testEfdDoesNotRetryNonRetriableNewTest() async throws {
        let (runner, efd) = efdRunner(known: [],
                                      tests: ["newTest": .fail("Should fail", tags: .init(retriable: false))])
        let tests = try await extractTests(runner.run())
        XCTAssertNotNil(tests["newTest"])
        XCTAssertEqual(tests["newTest"]?.runs.count, 1)
        XCTAssertEqual(tests["newTest"]?.runs.filter { $0.status == .fail }.count, 1)
        XCTAssertEqual(tests["newTest"]?.runs.filter { $0.xcStatus == .fail }.count, 1)
        XCTAssertEqual(tests["newTest"]?.isSucceeded, false)
        XCTAssertEqual(efd.testCounters.newTests, 1)
        XCTAssertNil(tests["newTest"]?.runs.first?.tags[DDEfdTags.testIsRetry])
        XCTAssertNil(tests["newTest"]?.runs.first?.tags[DDEfdTags.testRetryReason])
        XCTAssertNil(tests["newTest"]?.runs.first?.tags[DDTestTags.testFailureSuppressionReason])
        XCTAssertEqual(tests["newTest"]?.runs.filter { $0.tags[DDTestTags.testIsNew] == "true" }.count, 1)
        XCTAssertEqual(tests["newTest"]?.runs.last?.tags[DDTestTags.testFinalStatus], DDTagValues.statusFail)
    }

    func testSlowTestRetriesTableBuckets() {
        let table = TracerSettings.EFD.TimeTable(attrs: ["5s": 10, "10s": 5, "30s": 3, "5m": 2])
        // Thresholds are strict upper bounds: a duration equal to a threshold
        // belongs to the next bucket, and everything above the table gets 0
        let expected: [(duration: TimeInterval, repeats: UInt)] = [
            (0, 10), (1, 10), (4.9, 10),
            (5, 5), (6, 5), (9.9, 5),
            (10, 3), (29.9, 3),
            (30, 2), (299.9, 2),
            (300, 0), (700, 0)
        ]
        for (duration, repeats) in expected {
            XCTAssertEqual(table.repeats(for: duration), repeats, "duration \(duration)")
        }
        // An empty table has no budget for any duration
        XCTAssertEqual(TracerSettings.EFD.TimeTable().repeats(for: 1), 0)
    }

    func testCustomBucketsTimeTable() {
        let table = RetryBuckets(7, 6, 4, 3, 2).timeTable
        let expected: [(duration: TimeInterval, repeats: UInt)] = [
            (0, 7), (4.9, 7),
            (5, 6), (9.9, 6),
            (10, 4), (29.9, 4),
            (30, 3), (299.9, 3),
            // The last bucket has no upper bound, so slow tests are still retried
            (300, 2), (7200, 2)
        ]
        for (duration, repeats) in expected {
            XCTAssertEqual(table.repeats(for: duration), repeats, "duration \(duration)")
        }
    }

    func testFactoryCustomBucketsReplaceBackendTimeTable() async throws {
        let known = KnownTests(tests: ["EFDModule": ["EFDSuite": []]])
        let settings = TracerSettings.EFD(enabled: true, faultySessionThreshold: 30,
                                          slowTestRetries: .init(attrs: ["5s": 10, "10s": 5, "30s": 3, "5m": 2]))
        let log = Mocks.CatchLogger(isDebug: false)

        let backend = try await EarlyFlakeDetectionFactory(knownTests: known, settings: settings).create(log: log)
        XCTAssertEqual(backend.slowTestRetries.repeats(for: 1), 10)
        XCTAssertEqual(backend.slowTestRetries.repeats(for: 400), 0)

        let custom = try await EarlyFlakeDetectionFactory(knownTests: known, settings: settings,
                                                          customBuckets: RetryBuckets(3, 3, 2, 2, 1)).create(log: log)
        XCTAssertEqual(custom.slowTestRetries.repeats(for: 1), 3)
        XCTAssertEqual(custom.slowTestRetries.repeats(for: 20), 2)
        XCTAssertEqual(custom.slowTestRetries.repeats(for: 400), 1)
        XCTAssertEqual(custom.faultySessionThreshold, 30)
    }

    func testCustomBucketsRetrySlowNewTest() async throws {
        let efd = EarlyFlakeDetection(
            knownTests: KnownTests(tests: ["EFDModule": ["EFDSuite": []]]),
            slowTestRetries: RetryBuckets(2, 2, 2, 2, 4).timeTable,
            faultySessionThreshold: 30,
            log: Mocks.CatchLogger(isDebug: false)
        )
        let runner = Mocks.Runner(features: [efd, KnownTests(tests: ["EFDModule": ["EFDSuite": []]]), AdditionalTags()],
                                  tests: ["EFDModule": ["EFDSuite": .init(tests: ["newTest": .pass(400)])]])
        let tests = try extractTests(await runner.run())
        // A test slower than 5 minutes uses the last bucket instead of aborting EFD as slow
        XCTAssertEqual(tests["newTest"]?.runs.count, 4)
        XCTAssertEqual(tests["newTest"]?.runs.filter { $0.tags[DDEfdTags.testIsRetry] == "true" }.count, 3)
        XCTAssertNil(tests["newTest"]?.runs.last?.tags[DDEfdTags.testEfdAbortReason])
    }

    func extractTests(_ session: Mocks.Session) throws -> [String: Mocks.Group] {
        guard let suite = session["EFDModule"]?["EFDSuite"] else {
            throw InternalError(description: "Can't get EFDModule and EFDSuite")
        }
        return suite.tests
    }
    
    func efdRunner(known: [String], tests: KeyValuePairs<String, Mocks.Runner.TestMethod>) -> (Mocks.Runner, EarlyFlakeDetection) {
        let efd = EarlyFlakeDetection(
            knownTests: KnownTests(tests: ["EFDModule": ["EFDSuite": known]]),
            slowTestRetries: .init(attrs: ["5s": 10, "30s": 5, "1m": 2, "5m": 1]),
            faultySessionThreshold: 30,
            log: Mocks.CatchLogger(isDebug: false)
        )
        let knownFeature = KnownTests(tests: ["EFDModule": ["EFDSuite": known]])
        return (Mocks.Runner(features: [efd, knownFeature, AdditionalTags()],
                             tests: ["EFDModule": ["EFDSuite": .init(tests: tests)]]), efd)
    }
    
    func efdAndAtrRunner(known: [String], tests: KeyValuePairs<String, Mocks.Runner.TestMethod>) -> (Mocks.Runner, EarlyFlakeDetection) {
        let runner = efdRunner(known: known, tests: tests)
        let atr = AutomaticTestRetries(failedTestRetriesCount: 5, failedTestTotalRetriesMax: 1000)
        var features = runner.0.features.features
        features.insert(atr, at: 1)
        runner.0.features = features
        return runner
    }
}
