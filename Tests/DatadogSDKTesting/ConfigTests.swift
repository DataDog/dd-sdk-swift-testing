/*
 * Unless explicitly stated otherwise all files in this repository are licensed under the Apache License Version 2.0.
 * This product includes software developed at Datadog (https://www.datadoghq.com/).
 * Copyright 2020-Present Datadog, Inc.
 */

import XCTest
@testable import DatadogSDKTesting

class ConfigTests: XCTestCase {
    let log = Mocks.CatchLogger(isDebug: false)

    func testWhenDatadogSettingsAreSetInEnvironment_TheyAreStoredCorrectly() {
        var testEnvironment = [String: SpanAttributeConvertible]()
        testEnvironment["DD_API_KEY"] = "token5a101f16"
        testEnvironment["DD_SERVICE"] = "testService"
        testEnvironment["DD_ENV"] = "testEnv"

        let config = Config(env: reader(env: testEnvironment), log: log)
        
        XCTAssertEqual(config.apiKey, "token5a101f16")
        XCTAssertEqual(config.environment, "testEnv")
        XCTAssertEqual(config.service, "testService")
    }
    
    
    func testWhenDatadogSettingsAreSetInInfoPlist_TheyAreStoredCorrectly() {
        var testInfoDictionary = [String: String]()
        testInfoDictionary["DD_API_KEY"] = "token5a101f16"
        testInfoDictionary["DD_SERVICE"] = "testService"
        testInfoDictionary["DD_ENV"] = "testEnv"

        let config = Config(env: reader(info: testInfoDictionary), log: log)
        
        XCTAssertEqual(config.apiKey, "token5a101f16")
        XCTAssertEqual(config.environment, "testEnv")
        XCTAssertEqual(config.service, "testService")
    }
    
    func testWhenDatadogSettingsAreSetInEnvironmentAndPlist_EnvironmentTakesPrecedence() {
        var testEnvironment = [String: SpanAttributeConvertible]()
        testEnvironment["DD_API_KEY"] = "token5a101f16"
        testEnvironment["DD_SERVICE"] = "testService"
        testEnvironment["DD_ENV"] = "testEnv"

        var testInfoDictionary = [String: String]()
        testInfoDictionary["DD_API_KEY"] = "token5a101f162"
        testInfoDictionary["DD_SERVICE"] = "testService2"
        testInfoDictionary["DD_ENV"] = "testEnv2"

        let config = Config(env: reader(env: testEnvironment, info: testInfoDictionary), log: log)
        XCTAssertEqual(config.apiKey, "token5a101f16")
        XCTAssertEqual(config.environment, "testEnv")
        XCTAssertEqual(config.service, "testService")
    }

    func testWhenNoConfigurationEnvironmentAreSet_DefaultValuesAreUsed() {
        let config = Config(env: reader(), log: log)
        XCTAssertEqual(config.disableNetworkInstrumentation, false)
        XCTAssertEqual(config.enableStdoutInstrumentation, false)
        XCTAssertEqual(config.enableStderrInstrumentation, false)
        XCTAssertEqual(config.disableHeadersInjection, false)
        XCTAssertEqual(config.extraHTTPHeaders, nil)
        XCTAssertEqual(config.excludedURLS, nil)
        XCTAssertEqual(config.enableRecordPayload, false)
        XCTAssertEqual(config.disableCrashHandler, false)
    }

    func testWhenConfigurationEnvironmentAreSet_TheyAreStoredCorrectly() {
        var testEnvironment = [String: SpanAttributeConvertible]()
        testEnvironment["DD_DISABLE_NETWORK_INSTRUMENTATION"] = "1"
        testEnvironment["DD_ENABLE_STDOUT_INSTRUMENTATION"] = "yes"
        testEnvironment["DD_ENABLE_STDERR_INSTRUMENTATION"] = "true"
        testEnvironment["DD_DISABLE_HEADERS_INJECTION"] = "YES"
        testEnvironment["DD_INSTRUMENTATION_EXTRA_HEADERS"] = "header1,header2;header3 header4"
        testEnvironment["DD_EXCLUDED_URLS"] = "http://www.google"
        testEnvironment["DD_ENABLE_RECORD_PAYLOAD"] = "true"
        testEnvironment["DD_DISABLE_CRASH_HANDLER"] = "true"
        
        let config = Config(env: reader(env: testEnvironment), log: log)

        XCTAssertEqual(config.disableNetworkInstrumentation, true)
        XCTAssertEqual(config.enableStdoutInstrumentation, true)
        XCTAssertEqual(config.enableStderrInstrumentation, true)
        XCTAssertEqual(config.disableHeadersInjection, true)
        XCTAssertEqual(config.extraHTTPHeaders?.count, 4)
        XCTAssertEqual(config.excludedURLS?.count, 1)
        XCTAssertEqual(config.enableRecordPayload, true)
        XCTAssertEqual(config.disableCrashHandler, true)
    }

    func testWhenConfigurationPListAreSet_TheyAreStoredCorrectly() {
        var testInfoDictionary = [String: String]()
        testInfoDictionary["DD_DISABLE_NETWORK_INSTRUMENTATION"] = "1"
        testInfoDictionary["DD_ENABLE_STDOUT_INSTRUMENTATION"] = "yes"
        testInfoDictionary["DD_ENABLE_STDERR_INSTRUMENTATION"] = "true"
        testInfoDictionary["DD_DISABLE_HEADERS_INJECTION"] = "YES"
        testInfoDictionary["DD_INSTRUMENTATION_EXTRA_HEADERS"] = "header1,header2;header3 header4"
        testInfoDictionary["DD_EXCLUDED_URLS"] = "http://www.google"
        testInfoDictionary["DD_ENABLE_RECORD_PAYLOAD"] = "true"
        testInfoDictionary["DD_DISABLE_CRASH_HANDLER"] = "true"
        
        let config = Config(env: reader(info: testInfoDictionary), log: log)

        XCTAssertEqual(config.disableNetworkInstrumentation, true)
        XCTAssertEqual(config.enableStdoutInstrumentation, true)
        XCTAssertEqual(config.enableStderrInstrumentation, true)
        XCTAssertEqual(config.disableHeadersInjection, true)
        XCTAssertEqual(config.extraHTTPHeaders?.count, 4)
        XCTAssertEqual(config.excludedURLS?.count, 1)
        XCTAssertEqual(config.enableRecordPayload, true)
        XCTAssertEqual(config.disableCrashHandler, true)
    }

    func testWhenConfigurationEnvironmentAndPListAreSet_EnvironmentTakesPrecedence() {
        var testEnvironment = [String: SpanAttributeConvertible]()
        testEnvironment["DD_DISABLE_NETWORK_INSTRUMENTATION"] = "1"
        testEnvironment["DD_ENABLE_STDOUT_INSTRUMENTATION"] = "yes"
        testEnvironment["DD_ENABLE_STDERR_INSTRUMENTATION"] = "true"
        testEnvironment["DD_DISABLE_HEADERS_INJECTION"] = "YES"
        testEnvironment["DD_INSTRUMENTATION_EXTRA_HEADERS"] = "header1,header2;header3 header4"
        testEnvironment["DD_EXCLUDED_URLS"] = "http://www.google"
        testEnvironment["DD_ENABLE_RECORD_PAYLOAD"] = "true"
        testEnvironment["DD_DISABLE_CRASH_HANDLER"] = "true"

        var testInfoDictionary = [String: String]()
        testInfoDictionary["DD_DISABLE_NETWORK_INSTRUMENTATION"] = "0"
        testInfoDictionary["DD_ENABLE_STDOUT_INSTRUMENTATION"] = "no"
        testInfoDictionary["DD_ENABLE_STDERR_INSTRUMENTATION"] = "false"
        testInfoDictionary["DD_DISABLE_HEADERS_INJECTION"] = "NO"
        testInfoDictionary["DD_INSTRUMENTATION_EXTRA_HEADERS"] = "header1,header2"
        testInfoDictionary["DD_EXCLUDED_URLS"] = "http://www.microsoft.com"
        testInfoDictionary["DD_ENABLE_RECORD_PAYLOAD"] = "false"
        testInfoDictionary["DD_DISABLE_CRASH_HANDLER"] = "false"

        let config = Config(env: reader(env: testEnvironment, info: testInfoDictionary), log: log)
        XCTAssertEqual(config.disableNetworkInstrumentation, true)
        XCTAssertEqual(config.enableStdoutInstrumentation, true)
        XCTAssertEqual(config.enableStderrInstrumentation, true)
        XCTAssertEqual(config.disableHeadersInjection, true)
        XCTAssertEqual(config.extraHTTPHeaders?.count, 4)
        XCTAssertEqual(config.excludedURLS?.count, 1)
        XCTAssertEqual(config.enableRecordPayload, true)
        XCTAssertEqual(config.disableCrashHandler, true)
    }
    
    private func reader(env: [String: SpanAttributeConvertible] = [:], info: [String: String] = [:]) -> EnvironmentReader {
        ProcessEnvironmentReader(environment: env.mapValues { $0.spanAttribute }, infoDictionary: info)
    }

    // MARK: - Runtime tags config parsing

    func testRuntimeTagsParsing() {
        let config = Config(env: reader(env: [
            "DD_TEST_OPTIMIZATION_RUNTIME_TAGS": #"{"os.platform":"iOS","os.architecture":"arm64","os.version":" 26.0 ","runtime.name":"Xcode","runtime.version":"26.1","runtime.vendor":"ignored","device.model":"ignored"}"#
        ]), log: log)
        XCTAssertEqual(config.runtimeTags, [
            "os.platform": "iOS", "os.architecture": "arm64", "os.version": "26.0",
            "runtime.name": "Xcode", "runtime.version": "26.1"
        ])
        let logs = log.logs.value
        XCTAssertEqual(logs.count, 2)
        XCTAssertTrue(logs.contains { $0.contains("\"runtime.vendor\"") })
        XCTAssertTrue(logs.contains { $0.contains("\"device.model\"") })
    }

    func testRuntimeTagsIgnoresEmptyValues() {
        let config = Config(env: reader(env: [
            "DD_TEST_OPTIMIZATION_RUNTIME_TAGS": #"{"os.version":"26.0","runtime.version":"  "}"#
        ]), log: log)
        XCTAssertEqual(config.runtimeTags, ["os.version": "26.0"])
        XCTAssertEqual(log.logs.value.count, 1)
        XCTAssertTrue(log.logs.value[0].contains("\"runtime.version\""))
    }

    func testRuntimeTagsUnsetOrBlank() {
        for value in ["", "  "] {
            log.clear()
            let config = Config(env: reader(env: ["DD_TEST_OPTIMIZATION_RUNTIME_TAGS": value]), log: log)
            XCTAssertEqual(config.runtimeTags, [:], "\(value) should set no override")
            XCTAssertEqual(log.logs.value, [], "\(value) should not log")
        }
    }

    func testRuntimeTagsInvalidValues() {
        let values = ["{invalid json}", #"["os.version"]"#, #""26.0""#, "null",
                      #"{"os.version":"26.0","os.platform":null}"#, #"{"os.architecture":64}"#]
        for value in values {
            log.clear()
            let config = Config(env: reader(env: ["DD_TEST_OPTIMIZATION_RUNTIME_TAGS": value]), log: log)
            XCTAssertEqual(config.runtimeTags, [:], "\(value) should set no override")
            XCTAssertEqual(log.logs.value.count, 1, "\(value) should log an error")
            XCTAssertTrue(log.logs.value.first?.contains("Invalid DD_TEST_OPTIMIZATION_RUNTIME_TAGS") ?? false)
        }
    }

    func testRuntimeTagsRemovedFromDDTags() {
        let config = Config(env: reader(env: [
            "DD_TEST_OPTIMIZATION_RUNTIME_TAGS": #"{"os.version":"26.0"}"#,
            "DD_TAGS": "os.version:from-dd-tags os.platform:from-dd-tags custom:value"
        ]), log: log)
        XCTAssertEqual(config.runtimeTags, ["os.version": "26.0"])
        XCTAssertEqual(config.tags, ["os.platform": "from-dd-tags", "custom": "value"])
        XCTAssertEqual(log.logs.value.count, 1)
        XCTAssertTrue(log.logs.value[0].contains("os.version:from-dd-tags"))
    }

    // MARK: - Dynamic ATR config parsing

    func testDynamicATRDisabledByDefault() {
        let config = Config(env: reader(), log: log)
        XCTAssertFalse(config.dynamicATREnabled)
        XCTAssertNil(config.dynamicATRBuckets)
    }

    func testDynamicATREnabledParsing() {
        for value in ["1", "true", "YES"] {
            let config = Config(env: reader(env: ["DD_CIVISIBILITY_DYNAMIC_ATR_ENABLED": value]), log: log)
            XCTAssertTrue(config.dynamicATREnabled, "\(value) should enable dynamic ATR")
        }
        for value in ["0", "false", "NO"] {
            let config = Config(env: reader(env: ["DD_CIVISIBILITY_DYNAMIC_ATR_ENABLED": value]), log: log)
            XCTAssertFalse(config.dynamicATREnabled, "\(value) should disable dynamic ATR")
        }
    }

    func testDynamicATRBucketsParsing() {
        // Valid buckets
        let config = Config(env: reader(env: ["DD_CIVISIBILITY_DYNAMIC_ATR_BUCKETS": "10,4,1,1,1"]), log: log)
        XCTAssertEqual(config.dynamicATRBuckets, RetryBuckets(10, 4, 1, 1, 1))
    }

    func testDynamicATRBucketsParsingWrongCount() {
        let config = Config(env: reader(env: ["DD_CIVISIBILITY_DYNAMIC_ATR_BUCKETS": "10,4,1"]), log: log)
        XCTAssertNil(config.dynamicATRBuckets)
    }

    func testDynamicATRBucketsParsingNonInteger() {
        let config = Config(env: reader(env: ["DD_CIVISIBILITY_DYNAMIC_ATR_BUCKETS": "10,foo,1,1,1"]), log: log)
        XCTAssertNil(config.dynamicATRBuckets)
    }

    func testDynamicATRBucketsParsingValueTooSmall() {
        let config = Config(env: reader(env: ["DD_CIVISIBILITY_DYNAMIC_ATR_BUCKETS": "0,4,1,1,1"]), log: log)
        XCTAssertNil(config.dynamicATRBuckets)
    }

    func testDynamicATRBucketsParsingValueTooLarge() {
        let config = Config(env: reader(env: ["DD_CIVISIBILITY_DYNAMIC_ATR_BUCKETS": "21,4,1,1,1"]), log: log)
        XCTAssertNil(config.dynamicATRBuckets)
    }

    func testDynamicATRBucketsEmptyString() {
        let config = Config(env: reader(env: ["DD_CIVISIBILITY_DYNAMIC_ATR_BUCKETS": ""]), log: log)
        XCTAssertNil(config.dynamicATRBuckets)
    }

    func testDynamicATRBucketsRejectEmptyFields() {
        for value in [",1,1,1,1", "1,,1,1,1", "1,1,1,1,"] {
            let config = Config(env: reader(env: ["DD_CIVISIBILITY_DYNAMIC_ATR_BUCKETS": value]), log: log)
            XCTAssertNil(config.dynamicATRBuckets, "\(value) must be rejected")
        }
    }

    // MARK: - EFD buckets config parsing

    func testEFDBucketsUnsetByDefault() {
        let config = Config(env: reader(), log: log)
        XCTAssertNil(config.efdBuckets)
    }

    func testEFDBucketsParsing() {
        let config = Config(env: reader(env: ["DD_CIVISIBILITY_EFD_BUCKETS": "10,5,3,2,1"]), log: log)
        XCTAssertEqual(config.efdBuckets, RetryBuckets(10, 5, 3, 2, 1))
        // EFD buckets don't depend on the Dynamic ATR ones
        XCTAssertNil(config.dynamicATRBuckets)
    }

    func testEFDBucketsRejectInvalidValues() {
        for value in ["", "10,5,3", "10,foo,3,2,1", "0,5,3,2,1", "21,5,3,2,1", "1,,1,1,1", "1,1,1,1,"] {
            let config = Config(env: reader(env: ["DD_CIVISIBILITY_EFD_BUCKETS": value]), log: log)
            XCTAssertNil(config.efdBuckets, "\(value) must be rejected")
        }
    }
}
