# Datadog SDK for Swift Test Optimization

This SDK is part of Datadog's [Test Optimization](https://docs.datadoghq.com/tests/) product.
A more comprehensive and updated documentation can be found at [Test Optimization - Swift](https://docs.datadoghq.com/tests/setup/swift/).

## Supported platforms

- iOS 15+
- tvOS 15+
- macOS 12+
- Mac Catalyst 15+
- watchOS 9+
- visionOS 1+

UI tests, code coverage post-processing, Test Impact Analysis, and dSYM symbolication require simulator or macOS host execution.

## Getting Started

Link your test targets with the framework (you can use SPM or direct linking )

Set the following environment variables to the Test Action:

```sh
DD_TEST_RUNNER=1
DD_API_KEY=<your current api key>
SRCROOT=$(SRCROOT)
```

You my want to set other environment variables to

```shell
DD_ENV=<The environment you want to report>
DD_SERVICE=<The name of the service you want to report>
DD_SITE=<The Datadog site to upload results to>
```

Depending on your CI service, you must also set the environment variables to be read from the test executions. See [CI Providers Environment Variables](https://docs.datadoghq.com/tests/setup/swift/#ci-provider-environment-variables) for details of your specific CI.

### Git metadata

Git metadata uses explicit `DD_GIT_*` overrides first, then the readable local Git checkout. CI-provider Git metadata is used only when Git or the checkout cannot be read. This applies to SHA, repository URL, branch/tag, author, committer, and message. CI job and pull-request relationship metadata are preserved.

Use `DD_GIT_BRANCH`, `DD_GIT_TAG` or `DD_GIT_REPOSITORY_URL` to supply a value absent from a readable checkout.

## UI Tests

For UI Tests, this SDK will automatically integrate with the RUM SDK in your application. Environment variables only need to be set in the test target, since the framework automatically injects these values to the application.

If your don't use RUM SDK, this SDK can be linked with the Application too. Don't ship your app with this SDK, it should be linked only to the test builds.

## Auto Instrumentation

>Boolean variables can use any of: "1","0","true","false", "YES", "NO"
>String List variables accepts a list of elements separated by "," or ";"

### Enabling Logs Auto Instrumentation

```shell
DD_ENABLE_STDOUT_INSTRUMENTATION # Captures messages written to `stdout` (e.g `print()` ) and reports them as Logs. (Implies charges for Logs product) (Boolean)
DD_ENABLE_STDERR_INSTRUMENTATION #  Captures messages written to `stderr` (e.g `NSLog()`, UITest steps ) and reports them as Logs. (Implies charges for Logs product) (Boolean)
```

### Configuring Network Auto Instrumentation

For Network autoinstrumentation there are other settings that you can configure

```shell
DD_DISABLE_NETWORK_INSTRUMENTATION # Disables all network instrumentation (Boolean)
DD_DISABLE_HEADERS_INJECTION # Disables all injection of tracing headers (Boolean)
DD_INSTRUMENTATION_EXTRA_HEADERS # Specific extra headers that you want the tool to log (String List)
DD_EXCLUDED_URLS # Urls that you dont want to log or inject headers into(String List)
DD_ENABLE_RECORD_PAYLOAD # It enables reporting a subset of the payloads in requests and responses (Boolean)
DD_MAX_PAYLOAD_SIZE # It sets the maximum size that will be reported from the payload, 1024 by default (Integer)
```

You can also disable or enable specific autoinstrumentation in some of the tests from Swift or Objective-C by importing the module `DatadogSDKTesting` and using the class: `DDInstrumentationControl`.

### Disable crash handling

You should never need to do it, but in some ***very specific cases*** you may want to disable crash reporting for tests (e.g. you want to test your own crash handler, ... ):
```shell
DD_DISABLE_CRASH_HANDLER # Disables crash handling and reporting. (Boolean) WARNING, read note below
```
> You must know that if you disable crash reporting, crashing tests wont be reported to the backend and wont appear as a failure. If you really, really need to do this for any of your tests, run it as a totally separated target, so you dont disable it for the rest of the tests

### Dynamic Auto Test Retries

By default, Auto Test Retries uses a flat per-test retry limit (`DD_CIVISIBILITY_FLAKY_RETRY_COUNT`). When dynamic ATR is enabled, the number of retries allowed for a failed test run is determined by how long that run took, instead of by the flat per-test retry limit. The session-wide retry limit (`DD_CIVISIBILITY_TOTAL_FLAKY_RETRY_COUNT`) still applies. Dynamic ATR only changes how the per-test budget is calculated: it needs Auto Test Retries itself to be enabled, both by `DD_CIVISIBILITY_FLAKY_RETRY_ENABLED` and by the backend. If Auto Test Retries is disabled, dynamic ATR is disabled too.

Retry budgets come from the same duration-based retry timetable the backend provides for Early Flake Detection, so its buckets and their boundaries are defined by the backend. Tests longer than the last bucket of the timetable are not retried. Setting `DD_CIVISIBILITY_DYNAMIC_ATR_BUCKETS` replaces that timetable with five fixed buckets. If the backend provides no timetable and no buckets are configured, the flat per-test retry limit is used.

```shell
DD_CIVISIBILITY_DYNAMIC_ATR_ENABLED # Enables dynamic, duration-based Auto Test Retries budgets (Boolean, default: false)
DD_CIVISIBILITY_DYNAMIC_ATR_BUCKETS # Comma-separated list of five integers in [1, 20]: the retry budgets for runs under 5s, under 10s, under 30s, under 5m and 5m or longer. Thresholds are strict upper bounds, like the ones in the backend timetable. When unset or empty, the retry timetable from the backend is used. Only takes effect when DD_CIVISIBILITY_DYNAMIC_ATR_ENABLED is enabled. (String)
```

### Early Flake Detection retry buckets

Early Flake Detection retries new tests a number of times that depends on how long their first run took. By default, that number comes from the duration-based retry timetable provided by the backend, and tests longer than its last bucket are not retried (EFD is aborted for them as slow). Setting `DD_CIVISIBILITY_EFD_BUCKETS` replaces that timetable with five fixed buckets. The last bucket has no upper bound, so slow tests are retried too.

```shell
DD_CIVISIBILITY_EFD_BUCKETS # Comma-separated list of five integers in [1, 20]: the number of executions for new tests whose run took under 5s, under 10s, under 30s, under 5m and 5m or longer. Thresholds are strict upper bounds, like the ones in the backend timetable. When unset or empty, the retry timetable from the backend is used. Only takes effect when Early Flake Detection is enabled. (String)
```

## Test automation exclusions

Tests can be excluded from Datadog automation with declarations in the test source code:

- **Non-retriable** tests are excluded from Datadog Auto Test Retries, Early Flake Detection
  and Attempt to Fix. Backend-assigned quarantine and disabling still apply to them.
- **Prevent failure suppression** stops Datadog quarantine and disabling from
  controlling the test: a disabled test runs and a failure stays blocking. Retries remain available.

Both can be applied together. They can be declared on a suite (type) and overridden for a single test.
Explicit framework skips, test selection, Test Impact Analysis, and framework-native retries keep their normal behavior.

### Swift Testing

Use tags alongside the `.datadogTesting` trait. The most specific declaration wins: test tags override suite tags,
nested suite tags override parent suite tags.

```swift
@Suite(.datadogTesting, .tags(.dd.nonretriable, .dd.preventFailureSuppression))
struct CriticalTests {
    @Test
    func criticalOperation() throws {
        // Not retried by Datadog, failure is never suppressed
    }

    @Test(.tags(.dd.retriable, .dd.allowFailureSuppression))
    func flakyOperation() throws {
        // Overrides the suite: can be retried, quarantined and disabled
    }
}
```

### XCTest

Use the SDK type and method tag declarations. A method tag overrides the type tag.

```swift
final class CriticalTests: XCTestCase, FinalTaggedType {
    static var finalTypeTags: FinalTypeTags<CriticalTests> {
        withTagger { tagger in
            // all tests of the type
            tagger.set(type: .retriable, to: false)
            tagger.set(type: .preventFailureSuppression, to: true)
            // override for a single test
            tagger.set(instance: .retriable, to: true, method: "testFlakyOperation")
            tagger.set(instance: .preventFailureSuppression, to: false, method: "testFlakyOperation")
        }
    }

    func testCriticalOperation() throws {}
    func testFlakyOperation() throws {}
}
```

Objective-C test classes implement `DDTaggedType` and use `DDTag.retriableType`, `DDTag.retriableInstanceMethod`,
`DDTag.preventFailureSuppressionType` and `DDTag.preventFailureSuppressionInstanceMethod` with `DDTypeTagger`.

### Reported tags

Test events include `test.test_management.no_auto_retry: true` for non-retriable tests and
`test.test_management.prevent_failure_suppression: true` for tests with failure suppression prevented.
Backend-assigned quarantine, disabled, and Attempt to Fix tags remain visible even when a declaration
overrides the execution policy.

## Custom tags

### Environment variables

You can use `DD_TAGS` environment variable. It must contain pairs of `key:tag` separated by spaces. For example:

```shell
DD_TAGS="tag-key-0:tag-value-0 tag-key-1:tag-value-1"
```

If one of your values starts with the `$` character, it will be replaced with the environment variable with the same name if it exists, example:

```shell
DD_TAGS="home:$HOME"
```
It also supports replacing a environment variable at the beggining of the value if contains non env variables supported characters (`a-z`,  `A-Z` or `_`):

```shell
FOO = BAR
DD_TAGS="key1:$FOO-v1" # expected: key1:BAR-v1
```

### Inside test code

You can add custom tags inside your test methods. The static property `DDTest.current` will return the current test instance if called inside the test method scope.

```swift
// Somewhere inside the test method
DDTest.current!.setTag(key: "key1", value: "value1")
```

## Using Info.plist for configuration

Alternatively to setting environment variables, all configuration values can be provided by adding them to the `Info.plist` file of the Test bundle (not the App bundle). If the same setting is set both in an environment variable and in the `Info.plist` file, the environment variable takes precedence.

## Contributing

Pull requests are welcome. First, open an issue to discuss what you would like to change. For more information, read the [Contributing Guide](CONTRIBUTING.md).

## License

[Apache License, v2.0](LICENSE)
