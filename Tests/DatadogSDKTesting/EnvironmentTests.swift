/*
 * Unless explicitly stated otherwise all files in this repository are licensed under the Apache License Version 2.0.
 * This product includes software developed at Datadog (https://www.datadoghq.com/).
 * Copyright 2020-Present Datadog, Inc.
 */

@testable import DatadogSDKTesting
import OpenTelemetryApi
import OpenTelemetrySdk
import XCTest
import EventsExporter

struct FixtureError: Error, CustomStringConvertible {
    let description: String
}

class EnvironmentTests: XCTestCase {
    // list of attributes stored as json
    let jsonAttributes = ["_dd.ci.env_vars", "ci.node.labels"]
    
    func testAddTagsToMetadata() {
        var testEnvironment = [String: SpanAttributeConvertible]()
        testEnvironment["JENKINS_URL"] = "http://jenkins.com/"
        testEnvironment["GIT_URL"] = "/test/repo"
        testEnvironment["GIT_COMMIT"] = "37e376448b0ac9b7f54404"
        testEnvironment["WORKSPACE"] = "/build"
        testEnvironment["BUILD_TAG"] = "pipeline1"
        testEnvironment["BUILD_NUMBER"] = "45"
        testEnvironment["BUILD_URL"] = "http://jenkins.com/build"
        testEnvironment["GIT_BRANCH"] = "/origin/develop"
        testEnvironment["JOB_NAME"] = "job1"

        let metadata = SpanMetadata(libraryVersion: "1.0", env: createEnv(testEnvironment), capabilities: .allCapabilities)
        
        
        XCTAssertEqual(metadata[string: .allTest, DDCITags.ciProvider], "jenkins")
        XCTAssertEqual(metadata[string: .allTest, DDCITags.ciPipelineId], "pipeline1")
        XCTAssertEqual(metadata[string: .allTest, DDCITags.ciPipelineNumber], "45")
        XCTAssertEqual(metadata[string: .allTest, DDCITags.ciPipelineURL], "http://jenkins.com/build")
        XCTAssertEqual(metadata[string: .allTest, DDCITags.ciPipelineName], "job1")
        XCTAssertEqual(metadata[string: .allTest, DDCITags.ciWorkspacePath], "/build")
        XCTAssertEqual(metadata[string: .allTest, DDGitTags.gitRepository], "/test/repo")
        XCTAssertEqual(metadata[string: .allTest, DDGitTags.gitCommitSha], "37e376448b0ac9b7f54404")
        XCTAssertEqual(metadata[string: .allTest, DDGitTags.gitBranch], "develop")
        
        XCTAssertEqual(metadata[string: .allTest, DDOSTags.osArchitecture], PlatformUtils.getPlatformArchitecture())
        XCTAssertEqual(metadata[string: .allTest, DDOSTags.osPlatform], PlatformUtils.getRunningPlatform())
        XCTAssertEqual(metadata[string: .allTest, DDOSTags.osVersion], PlatformUtils.getPlatformVersion())
        XCTAssertEqual(metadata[string: .allTest, DDDeviceTags.deviceModel], PlatformUtils.getDeviceModel())
        XCTAssertEqual(metadata[string: .allTest, DDDeviceTags.deviceName], PlatformUtils.getDeviceName())
        let runtimeInfo = PlatformUtils.getRuntimeInfo()
        XCTAssertEqual(metadata[string: .allTest, DDRuntimeTags.runtimeName], runtimeInfo.runtimeName)
        XCTAssertEqual(metadata[string: .allTest, DDRuntimeTags.runtimeVersion], runtimeInfo.runtimeVersion)
        XCTAssertEqual(metadata[string: .allTest, DDUISettingsTags.uiSettingsLocalization], PlatformUtils.getLocalization())
        
        XCTAssertEqual(metadata[string: .test, DDLibraryCapabilitiesTags.testImpactAnalysis], "1")
        XCTAssertEqual(metadata[string: .test, DDLibraryCapabilitiesTags.earlyFlakeDetection], "1")
        XCTAssertEqual(metadata[string: .test, DDLibraryCapabilitiesTags.autoTestRetries], "1")
        XCTAssertEqual(metadata[string: .test, DDLibraryCapabilitiesTags.impactedTests], "1")
        XCTAssertEqual(metadata[string: .test, DDLibraryCapabilitiesTags.failFastTestOrder], "1")
        XCTAssertEqual(metadata[string: .test, DDLibraryCapabilitiesTags.testManagementQuarantine], "1")
        XCTAssertEqual(metadata[string: .test, DDLibraryCapabilitiesTags.testManagementDisable], "1")
        XCTAssertEqual(metadata[string: .test, DDLibraryCapabilitiesTags.testManagementAttemptToFix], "5")
    }

    func testWhenNotRunningInCI_CITagsAreNotAdded() {
        var testEnvironment = [String: SpanAttributeConvertible]()
        testEnvironment["SRCROOT"] = ProcessInfo.processInfo.environment["SRCROOT"]

        let metadata = SpanMetadata(libraryVersion: "1.0", env: createEnv(testEnvironment), capabilities: .libraryCapabilities)
        
        XCTAssertNotNil(metadata[.allTest, DDCITags.ciWorkspacePath])
        XCTAssertNil(metadata[.allTest, DDCITags.ciProvider])
    }
    
    func testSessionName() {
        let emptyEnv = createEnv([:])
        let metadata1 = SpanMetadata(libraryVersion: "1.0",
                                     env: createEnv([EnvironmentKey.sessionName.rawValue: "MyCoolSession"]),
                                     capabilities: .libraryCapabilities)
        let metadata2 = SpanMetadata(libraryVersion: "1.0",
                                     env: createEnv(["GITLAB_CI": "1",
                                                     "CI_JOB_NAME": "job1"]),
                                     capabilities: .libraryCapabilities)
        let metadata3 = SpanMetadata(libraryVersion: "1.0", env: emptyEnv, capabilities: .libraryCapabilities)
        
        XCTAssertEqual(metadata1[string: .allTest, DDTestSessionTags.testSessionName], "MyCoolSession")
        XCTAssertEqual(metadata2[string: .allTest, DDTestSessionTags.testSessionName], "job1-\(emptyEnv.testCommand)")
        XCTAssertEqual(metadata3[string: .allTest, DDTestSessionTags.testSessionName], emptyEnv.testCommand)
    }
    
    func testRuntimeTagsOverrideBaseConfigurations() {
        let detected = createEnv([:]).baseConfigurations
        let env = createEnv([EnvironmentKey.runtimeTags.rawValue: #"{"os.version":"6.12.0","runtime.version":"5.9.0"}"#])
        let metadata = SpanMetadata(libraryVersion: "1.0", env: env, capabilities: .libraryCapabilities)

        XCTAssertEqual(env.baseConfigurations[DDOSTags.osVersion], "6.12.0")
        XCTAssertEqual(env.baseConfigurations[DDRuntimeTags.runtimeVersion], "5.9.0")
        XCTAssertEqual(env.baseConfigurations[DDOSTags.osPlatform], detected[DDOSTags.osPlatform])
        XCTAssertEqual(env.baseConfigurations[DDDeviceTags.deviceModel], detected[DDDeviceTags.deviceModel])
        XCTAssertEqual(metadata[string: .allTest, DDOSTags.osVersion], "6.12.0")
        XCTAssertEqual(metadata[string: .allTest, DDRuntimeTags.runtimeVersion], "5.9.0")
    }

    func testRuntimeTagsOverrideDDTags() {
        let env = createEnv([
            EnvironmentKey.runtimeTags.rawValue: #"{"os.version":"6.12.0"}"#,
            EnvironmentKey.tags.rawValue: "os.version:from-dd-tags custom:value"
        ])
        let metadata = SpanMetadata(libraryVersion: "1.0", env: env, capabilities: .libraryCapabilities)

        XCTAssertEqual(metadata[string: .allTest, DDOSTags.osVersion], "6.12.0")
        XCTAssertNil(metadata[string: .test, DDOSTags.osVersion])
        XCTAssertEqual(metadata[string: .test, "custom"], "value")
    }

    func testService() {
        let emptyEnv = createEnv([:])
        let metadata1 = SpanMetadata(libraryVersion: "1.0",
                                     env: createEnv([EnvironmentKey.service.rawValue: "MyCoolService"]),
                                     capabilities: .libraryCapabilities)
        let metadata2 = SpanMetadata(libraryVersion: "1.0", env: emptyEnv, capabilities: .libraryCapabilities)
        
        XCTAssertEqual(metadata1[string: .allTest, DDTags.isUserProvidedService], "true")
        XCTAssertEqual(metadata2[string: .allTest, DDTags.isUserProvidedService], "false")
    }

    func testAddCustomTagsWithDDTags() {
        var testEnvironment = [String: SpanAttributeConvertible]()
        testEnvironment["DD_TAGS"] = "key1:value1 key2:value2 key3:value3 keyFoo:$FOO keyFooFoo:$FOOFOO keyMix:$FOO-v1"
        testEnvironment["FOO"] = "BAR"
        testEnvironment["SRCROOT"] = ProcessInfo.processInfo.environment["SRCROOT"]
        
        let metadata = SpanMetadata(libraryVersion: "1.0", env: createEnv(testEnvironment), capabilities: .libraryCapabilities)
        XCTAssertEqual(metadata[string: .test, "key1"], "value1")
        XCTAssertEqual(metadata[string: .test, "key2"], "value2")
        XCTAssertEqual(metadata[string: .test, "key3"], "value3")
        XCTAssertEqual(metadata[string: .test, "keyFoo"], "BAR")
        XCTAssertEqual(metadata[string: .test, "keyFooFoo"], "$FOOFOO")
        XCTAssertEqual(metadata[string: .test, "keyMix"], "BAR-v1")
        XCTAssertNotNil(metadata[string: .allTest, DDCITags.ciWorkspacePath])
    }

    func testRepositoryName() {
        var testEnvironment = [String: SpanAttributeConvertible]()
        testEnvironment["GITHUB_ACTION"] = "run"
        testEnvironment["GITHUB_REPOSITORY"] = "therepo"

        let env = createEnv(testEnvironment)

        XCTAssertEqual(env.git.repositoryURL?.description, "https://github.com/therepo.git")
        XCTAssertEqual(env.git.repositoryName, "therepo")
    }

    func testIfCommitHashFromEnvironmentIsNotSetGitFolderIsEvaluated() {
        var testEnvironment = [String: SpanAttributeConvertible]()
        testEnvironment["GITHUB_ACTION"] = "run"
        testEnvironment["GITHUB_SHA"] = nil
        testEnvironment["SRCROOT"] = ProcessInfo.processInfo.environment["SRCROOT"]

        let env = createEnv(testEnvironment)

        XCTAssertNotNil(env.git.commit?.message)
    }

    func testGitExecutablePrecedesConflictingProviderMetadata() {
        var testEnvironment = [String: SpanAttributeConvertible]()
        testEnvironment["GITHUB_ACTION"] = "run"
        testEnvironment["GITHUB_SHA"] = "environmentSHA"
        testEnvironment["SRCROOT"] = URL(fileURLWithPath: #file).deletingLastPathComponent().path
        testEnvironment["GITHUB_REPOSITORY"] = "provider/repository"
        testEnvironment["GITHUB_HEAD_REF"] = "provider-branch"

        let local = Environment.gitInfoAt(startingPath: #file)
        let env = createEnv(testEnvironment)

        XCTAssertNotNil(local)
        XCTAssertEqual(env.git.commit?.sha, local?.commit)
        XCTAssertEqual(env.git.commit?.message, local?.commitMessage)
        XCTAssertEqual(env.git.commit?.author?.name, local?.authorName)
        XCTAssertEqual(env.git.commit?.author?.email, local?.authorEmail)
        XCTAssertEqual(env.git.commit?.committer?.name, local?.committerName)
        XCTAssertEqual(env.git.commit?.committer?.email, local?.committerEmail)
        XCTAssertEqual(env.git.branch, local?.branch)
        XCTAssertEqual(env.git.tag, local?.tag)
        XCTAssertEqual(env.git.repositoryURL?.absoluteString, local?.repository)
        XCTAssertEqual(env.ci?.provider, "github")
    }

    func testIfCommitHashFromEnvironmentIsSetAndEqualsFromGitFolderThenGitFolderIsEvaluated() {
        let gitInfo = Environment.gitInfoAt(startingPath: #file)

        var testEnvironment = [String: SpanAttributeConvertible]()
        testEnvironment["GITHUB_WORKSPACE"] = "/tmp/folder"
        testEnvironment["GITHUB_SHA"] = gitInfo?.commit
        testEnvironment["SRCROOT"] = ProcessInfo.processInfo.environment["SRCROOT"]

        let env = createEnv(testEnvironment)

        XCTAssertNotNil(env.git.commit?.message)
        XCTAssertEqual(env.git.commit?.sha, gitInfo?.commit)
    }

    func testGitInfoIsNilWhenNotGitFolderExists() {
        let gitInfo = Environment.gitInfoAt(startingPath: "/Users/")
        XCTAssertNil(gitInfo)
    }
    
    // MARK: - GitHub CI Pull Request Tests
    func testGitHubCIPullRequestDetectionWithValidEventFile() throws {
        // Use the actual github-event.json fixture file
        let jsonURL = Bundle(for: type(of: self)).resourceURL!
            .appendingPathComponent("fixtures")
            .appendingPathComponent("github-event.json")
        
        var testEnvironment = [String: SpanAttributeConvertible]()
        testEnvironment["GITHUB_ACTIONS"] = "true"
        testEnvironment["GITHUB_REPOSITORY"] = "test-owner/test-repo"
        testEnvironment["GITHUB_SHA"] = "df289512a51123083a8e6931dd6f57bb3883d4c4"
        testEnvironment["GITHUB_BASE_REF"] = "main"  // Indicates pull request
        testEnvironment["GITHUB_EVENT_PATH"] = jsonURL.path
        testEnvironment["GITHUB_HEAD_REF"] = "test-branch"
        testEnvironment["GITHUB_RUN_ID"] = "123456789"
        
        let env = createEnv(testEnvironment)
        
        // Verify basic GitHub CI detection
        XCTAssertNotNil(env.ci)
        XCTAssertEqual(env.ci?.provider, "github")
        
        // Verify pull request metadata is extracted
        XCTAssertEqual(env.git.commitHead?.sha, "df289512a51123083a8e6931dd6f57bb3883d4c4")
        XCTAssertEqual(env.git.pullRequestBaseBranch?.name, "main")
        XCTAssertEqual(env.git.pullRequestBaseBranch?.sha, "52e0974c74d41160a03d59ddc73bb9f5adab054b")
        
        // Verify span attributes include pull request data
        let metadata = SpanMetadata(libraryVersion: "1.0", env: env, capabilities: .libraryCapabilities)
        XCTAssertEqual(metadata[string: .allTest, DDGitTags.gitCommitHeadSha], "df289512a51123083a8e6931dd6f57bb3883d4c4")
        XCTAssertEqual(metadata[string: .allTest, DDGitTags.gitPullRequestBaseBranch], "main")
        XCTAssertEqual(metadata[string: .allTest, DDGitTags.gitPullRequestBaseBranchSha], "52e0974c74d41160a03d59ddc73bb9f5adab054b")
    }
    
    func testMatchingPullRequestHeadUsesSelectedCommitDetailsWithoutFetch() throws {
        let checkout = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: checkout, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: checkout) }
        let fixture = Bundle(for: type(of: self)).resourceURL!.appendingPathComponent("fixtures/git/with_commits/git")
        try FileManager.default.copyItem(at: fixture, to: checkout.appendingPathComponent(".git"))
        try FileManager.default.removeItem(at: checkout.appendingPathComponent(".git/config"))
        let env = createEnv(["SRCROOT": checkout.path,
                             "DD_GIT_COMMIT_HEAD_SHA": "0797c248e019314fc1d91a483e859b32f4509953"])
        XCTAssertNil(env.git.commitHead?.message)
        env.fetchMergeHeadInfo(log: Log.instance)
        XCTAssertEqual(env.git.commitHead?.message, env.git.commit?.message)
        XCTAssertEqual(env.git.commitHead?.author?.name, "John Doe")
    }

    func testMatchingPullRequestHeadLoadsDetailsAfterShaOnlyOverride() throws {
        let checkout = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: checkout, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: checkout) }
        let command = "git -c safe.directory='\(checkout.path)' -C '\(checkout.path)' "
        _ = try Spawn.output(command + "init --quiet")
        let tree = try Spawn.output(command + "hash-object -w -t tree --stdin < /dev/null")
        let object = checkout.appendingPathComponent("commit.txt")
        func writeCommit(name: String, message: String, parent: String? = nil) throws -> String {
            let parentLine = parent.map { "parent \($0)\n" } ?? ""
            try "tree \(tree)\n\(parentLine)author \(name) <author@example.com> 1750000000 +0000\ncommitter \(name) <committer@example.com> 1750000001 +0000\n\n\(message)\n"
                .write(to: object, atomically: true, encoding: .utf8)
            return try Spawn.output(command + "hash-object -w -t commit '\(object.path)'")
        }
        let selected = try writeCommit(name: "PR Author", message: "Selected PR commit")
        let merge = try writeCommit(name: "Merge User", message: "Merge checkout", parent: selected)
        _ = try Spawn.output(command + "update-ref refs/heads/main \(merge)")
        _ = try Spawn.output(command + "symbolic-ref HEAD refs/heads/main")
        _ = try Spawn.output(command + "config remote.origin.url '\(checkout.path)'")
        _ = try Spawn.output(command + "config remote.origin.fetch '+refs/heads/*:refs/remotes/origin/*'")

        let env = createEnv(["SRCROOT": checkout.path, "DD_GIT_COMMIT_SHA": selected,
                             "DD_GIT_COMMIT_HEAD_SHA": selected])
        XCTAssertNil(env.git.commit?.message)
        env.fetchMergeHeadInfo(log: Log.instance)
        XCTAssertEqual(env.git.commitHead?.sha, selected)
        XCTAssertEqual(env.git.commitHead?.message, "Selected PR commit")
        XCTAssertEqual(env.git.commitHead?.author?.name, "PR Author")
        XCTAssertEqual(env.git.commitHead?.author?.email, "author@example.com")
        XCTAssertNotNil(env.git.commitHead?.author?.date)
        XCTAssertEqual(env.git.commitHead?.committer?.name, "PR Author")
        XCTAssertEqual(env.git.commitHead?.committer?.email, "committer@example.com")
        XCTAssertNotNil(env.git.commitHead?.committer?.date)
    }

    func testFetchMergeHeadInfoReadsLocalHeadWithoutRemote() throws {
        let checkout = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: checkout, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: checkout) }
        let command = "git -c safe.directory='\(checkout.path)' -C '\(checkout.path)' "
        _ = try Spawn.output(command + "init --quiet")
        let tree = try Spawn.output(command + "hash-object -w -t tree --stdin < /dev/null")
        let object = checkout.appendingPathComponent("commit.txt")
        func writeCommit(name: String, message: String, parent: String? = nil) throws -> String {
            let parentLine = parent.map { "parent \($0)\n" } ?? ""
            try "tree \(tree)\n\(parentLine)author \(name) <author@example.com> 1750000000 +0000\ncommitter \(name) <committer@example.com> 1750000001 +0000\n\n\(message)\n"
                .write(to: object, atomically: true, encoding: .utf8)
            return try Spawn.output(command + "hash-object -w -t commit '\(object.path)'")
        }
        let prHead = try writeCommit(name: "PR Author", message: "PR head commit")
        let merge = try writeCommit(name: "Merge User", message: "Merge checkout", parent: prHead)
        _ = try Spawn.output(command + "update-ref refs/heads/main \(merge)")
        _ = try Spawn.output(command + "symbolic-ref HEAD refs/heads/main")

        let logger = Mocks.CatchLogger(isDebug: true)
        let env = createEnv(["SRCROOT": checkout.path, "DD_GIT_COMMIT_HEAD_SHA": prHead], log: logger)
        XCTAssertEqual(env.git.commit?.sha, merge)
        XCTAssertNil(env.git.commitHead?.message)

        logger.clear()
        env.fetchMergeHeadInfo(log: logger)

        XCTAssertEqual(env.git.commitHead?.sha, prHead)
        XCTAssertEqual(env.git.commitHead?.message, "PR head commit")
        XCTAssertEqual(env.git.commitHead?.author?.name, "PR Author")
        XCTAssertEqual(env.git.commitHead?.author?.email, "author@example.com")
        XCTAssertNotNil(env.git.commitHead?.author?.date)
        XCTAssertEqual(env.git.commitHead?.committer?.name, "PR Author")
        XCTAssertEqual(env.git.commitHead?.committer?.email, "committer@example.com")
        XCTAssertNotNil(env.git.commitHead?.committer?.date)
        XCTAssertFalse(logger.logs.value.contains { $0.contains("fetch") })
    }

    func testGitHubCIMissingEventPathFile() {
        var testEnvironment = [String: SpanAttributeConvertible]()
        testEnvironment["GITHUB_ACTIONS"] = "true"
        testEnvironment["GITHUB_REPOSITORY"] = "test-owner/test-repo"
        testEnvironment["GITHUB_SHA"] = "df289512a51123083a8e6931dd6f57bb3883d4c4"
        testEnvironment["GITHUB_BASE_REF"] = "main"  // Indicates pull request
        // GITHUB_EVENT_PATH is missing
        testEnvironment["GITHUB_HEAD_REF"] = "test-branch"
        testEnvironment["GITHUB_RUN_ID"] = "123456789"
        
        let env = createEnv(testEnvironment)
        
        // Verify basic GitHub CI detection still works
        XCTAssertNotNil(env.ci)
        XCTAssertEqual(env.ci?.provider, "github")
        
        // Verify pull request metadata gracefully fails
        XCTAssertNil(env.git.commitHead?.sha)
        XCTAssertEqual(env.git.pullRequestBaseBranch?.name, "main")  // Still set from GITHUB_BASE_REF
        XCTAssertNil(env.git.pullRequestBaseBranch?.sha)
    }
    
    func testGitHubCIInvalidEventFile() throws {
        // Create a temporary file with invalid JSON
        let tempFile = FileManager.default.temporaryDirectory
            .appendingPathComponent("invalid-github-event.json")
        try "{ invalid json }".write(to: tempFile, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: tempFile) }
        
        var testEnvironment = [String: SpanAttributeConvertible]()
        testEnvironment["GITHUB_ACTIONS"] = "true"
        testEnvironment["GITHUB_REPOSITORY"] = "test-owner/test-repo"
        testEnvironment["GITHUB_SHA"] = "df289512a51123083a8e6931dd6f57bb3883d4c4"
        testEnvironment["GITHUB_BASE_REF"] = "main"  // Indicates pull request
        testEnvironment["GITHUB_EVENT_PATH"] = tempFile.path
        testEnvironment["GITHUB_HEAD_REF"] = "test-branch"
        testEnvironment["GITHUB_RUN_ID"] = "123456789"
        
        let env = createEnv(testEnvironment)
        
        // Verify basic GitHub CI detection still works
        XCTAssertNotNil(env.ci)
        XCTAssertEqual(env.ci?.provider, "github")
        
        // Verify pull request metadata gracefully fails
        XCTAssertNil(env.git.commitHead?.sha)
        XCTAssertEqual(env.git.pullRequestBaseBranch?.name, "main")  // Still set from GITHUB_BASE_REF
        XCTAssertNil(env.git.pullRequestBaseBranch?.sha)
    }
    
    func testGitHubCIEnvironmentOverrides() {
        var testEnvironment = [String: SpanAttributeConvertible]()
        testEnvironment["GITHUB_ACTIONS"] = "true"
        testEnvironment["GITHUB_REPOSITORY"] = "test-owner/test-repo"
        testEnvironment["GITHUB_SHA"] = "df289512a51123083a8e6931dd6f57bb3883d4c4"
        // Test environment override capabilities
        testEnvironment["DD_GIT_COMMIT_HEAD_SHA"] = "override-head-sha"
        testEnvironment["DD_GIT_PULL_REQUEST_BASE_BRANCH"] = "override-base-branch"
        testEnvironment["DD_GIT_PULL_REQUEST_BASE_BRANCH_SHA"] = "override-base-sha"
        
        let env = createEnv(testEnvironment)
        
        // Verify environment overrides work
        XCTAssertEqual(env.git.commitHead?.sha, "override-head-sha")
        XCTAssertEqual(env.git.pullRequestBaseBranch?.name, "override-base-branch")
        XCTAssertEqual(env.git.pullRequestBaseBranch?.sha, "override-base-sha")
        
        // Verify span attributes reflect overrides
        let metadata = SpanMetadata(libraryVersion: "1.0", env: env, capabilities: .libraryCapabilities)
        XCTAssertEqual(metadata[string: .allTest, DDGitTags.gitCommitHeadSha], "override-head-sha")
        XCTAssertEqual(metadata[string: .allTest, DDGitTags.gitPullRequestBaseBranch], "override-base-branch")
        XCTAssertEqual(metadata[string: .allTest, DDGitTags.gitPullRequestBaseBranchSha], "override-base-sha")
    }
    
    func testGithubCIJobIdVariable() {
        var testEnvironment = [String: SpanAttributeConvertible]()
        testEnvironment["GITHUB_ACTIONS"] = "true"
        testEnvironment["GITHUB_REPOSITORY"] = "test-owner/test-repo"
        testEnvironment["GITHUB_SHA"] = "df289512a51123083a8e6931dd6f57bb3883d4c4"
        testEnvironment["GITHUB_RUN_ID"] = "123456789"
        testEnvironment["JOB_CHECK_RUN_ID"] = "666666666"
        
        let env = createEnv(testEnvironment)
        
        XCTAssertEqual(env.ci?.jobId, "666666666")
        XCTAssertEqual(env.ci?.jobURL?.absoluteString, "https://github.com/test-owner/test-repo/actions/runs/123456789/job/666666666")
    }
    
    func testGithubCIJobLogFile() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir,
                                                withIntermediateDirectories: true)
        let tempFile = tempDir.appendingPathComponent("Worker_abacaba_123.log", isDirectory: false)
        try #"""
          {
            "test": 123,
            "job": {
              "t": 2,
              "d": [
                {
                  "k": "check_run_id",
                  "v": 5411116365.0
                }
              ]
            }
          }
        """#.write(toFile: tempFile.path, atomically: true, encoding: .utf8)
        defer {
            try? FileManager.default.removeItem(at: tempFile)
            try? FileManager.default.removeItem(at: tempDir)
        }
        
        var testEnvironment = [String: String]()
        testEnvironment["GITHUB_ACTIONS"] = "true"
        testEnvironment["GITHUB_REPOSITORY"] = "test-owner/test-repo"
        testEnvironment["GITHUB_SHA"] = "df289512a51123083a8e6931dd6f57bb3883d4c4"
        testEnvironment["GITHUB_RUN_ID"] = "123456789"
        
        let reader = ProcessEnvironmentReader(environment: testEnvironment, infoDictionary: [:])
        let parser = GithubCIEnvironmentReader(diagnosticDirs: [tempDir])
        let env = parser.read(env: reader)
        
        XCTAssertEqual(env.ci.jobId, "5411116365")
        XCTAssertEqual(env.ci.jobURL?.absoluteString, "https://github.com/test-owner/test-repo/actions/runs/123456789/job/5411116365")
    }

    func testSpecs() throws {
        let fixturesURL = Bundle(for: type(of: self)).resourceURL!
            .appendingPathComponent("fixtures")
            .appendingPathComponent("ci")
        let fileEnumerator = FileManager.default.enumerator(at: fixturesURL, includingPropertiesForKeys: nil)!

        var numTestedFiles = 0
        for case let fileURL as URL in fileEnumerator {
            // check is json
            guard fileURL.pathExtension == "json" else { continue }
            
            let ciName = fileURL.lastPathComponent
                .replacingOccurrences(of: ".json", with: "")
            
            numTestedFiles += 1
            
            do {
                try validateSpec(file: fileURL, ci: ciName)
            } catch {
                print("[FixtureError] JSON serialization failed on file: \(fileURL)")
                let content = try String(contentsOf: fileURL)
                if content.isEmpty {
                    print("[FixtureError] File is empty" + content)
                } else {
                    print("[FixtureError] content:\n" + content)
                }
                throw error
            }
        }
        XCTAssertGreaterThan(numTestedFiles, 0)
    }
    
    func testExplicitGitOverridesPrecedeReadableCheckout() {
        let env = createEnv([
            "SRCROOT": URL(fileURLWithPath: #file).deletingLastPathComponent().path,
            "GITHUB_ACTION": "run", "GITHUB_SHA": "provider-sha",
            "DD_GIT_COMMIT_SHA": "user-sha", "DD_GIT_REPOSITORY_URL": "https://example.com/user.git",
            "DD_GIT_BRANCH": "user-branch", "DD_GIT_TAG": "user-tag",
            "DD_GIT_COMMIT_MESSAGE": "user-message",
            "DD_GIT_COMMIT_AUTHOR_NAME": "user-author", "DD_GIT_COMMIT_AUTHOR_EMAIL": "user-author@example.com",
            "DD_GIT_COMMIT_COMMITTER_NAME": "user-committer", "DD_GIT_COMMIT_COMMITTER_EMAIL": "user-committer@example.com"
        ])
        XCTAssertEqual(env.git.commit?.sha, "user-sha")
        XCTAssertEqual(env.git.repositoryURL?.absoluteString, "https://example.com/user.git")
        XCTAssertEqual(env.git.branch, "user-branch")
        XCTAssertEqual(env.git.tag, "user-tag")
        XCTAssertEqual(env.git.commit?.message, "user-message")
        XCTAssertEqual(env.git.commit?.author?.name, "user-author")
        XCTAssertEqual(env.git.commit?.author?.email, "user-author@example.com")
        XCTAssertEqual(env.git.commit?.committer?.name, "user-committer")
        XCTAssertEqual(env.git.commit?.committer?.email, "user-committer@example.com")
    }

    func testShaOnlyOverrideDoesNotInheritAnotherCommitsAuthorOrMessage() {
        let env = createEnv([
            "SRCROOT": URL(fileURLWithPath: #file).deletingLastPathComponent().path,
            "GITHUB_ACTION": "run", "GITHUB_SHA": "provider-sha", "DD_GIT_COMMIT_SHA": "user-sha"
        ])
        XCTAssertEqual(env.git.commit?.sha, "user-sha")
        XCTAssertNil(env.git.commit?.message)
        XCTAssertNil(env.git.commit?.author)
        XCTAssertNil(env.git.commit?.committer)
    }

    func testProviderGitMetadataIsUsedWhenCheckoutCannotBeRead() {
        let env = createEnv([
            "SRCROOT": "/Users", "GITHUB_ACTION": "run", "GITHUB_SHA": "provider-sha",
            "GITHUB_REPOSITORY": "provider/repository", "GITHUB_HEAD_REF": "provider-branch"
        ])
        XCTAssertEqual(env.git.commit?.sha, "provider-sha")
        XCTAssertEqual(env.git.repositoryURL?.absoluteString, "https://github.com/provider/repository.git")
        XCTAssertEqual(env.git.branch, "provider-branch")
    }

    func testCommitOverrideOnlyRetainsAnExplicitTagOrTheSameCommitsTag() {
        let original = Environment.Git(tag: "local-tag", commit: .maybe(sha: "local-sha"))
        XCTAssertNil(original.updated(with: .init(commit: .maybe(sha: "other-sha"))).tag)
        XCTAssertEqual(original.updated(with: .init(commit: .maybe(sha: "local-sha"))).tag, "local-tag")
        XCTAssertEqual(original.updated(with: .init(tag: "user-tag", commit: .maybe(sha: "other-sha"))).tag, "user-tag")
    }

    func testCommitShaNormalization() {
        let sha1Upper = "B9F0FB3FDBb94c9d24b2c75b49663122a529e123"
        let sha1Lower = "b9f0fb3fdbb94c9d24b2c75b49663122a529e123"
        let sha256Upper = "ABCDEF0123456789abcdef0123456789ABCDEF0123456789abcdef0123456789"
        let sha256Lower = sha256Upper.lowercased()
        let fullwidthSha1 = String(repeating: "０", count: 40)
        let fullwidthSha256 = String(repeating: "Ａ", count: 64)

        XCTAssertEqual(Environment.Git.normalize(commitSha: sha1Upper), sha1Lower)
        XCTAssertEqual(Environment.Git.normalize(commitSha: sha256Upper), sha256Lower)
        XCTAssertEqual(Environment.Git.normalize(commitSha: "invalid"), "invalid")
        XCTAssertEqual(Environment.Git.normalize(commitSha: "ABCDEF"), "ABCDEF")
        XCTAssertEqual(Environment.Git.normalize(commitSha: fullwidthSha1), fullwidthSha1)
        XCTAssertEqual(Environment.Git.normalize(commitSha: fullwidthSha256), fullwidthSha256)

        XCTAssertEqual(Environment.Git.normalize(fullCommitSha: sha1Upper), sha1Lower)
        XCTAssertEqual(Environment.Git.normalize(fullCommitSha: sha256Upper), sha256Lower)
        XCTAssertNil(Environment.Git.normalize(fullCommitSha: "invalid"))
        XCTAssertNil(Environment.Git.normalize(fullCommitSha: "ABCDEF"))
        XCTAssertNil(Environment.Git.normalize(fullCommitSha: fullwidthSha1))
        XCTAssertNil(Environment.Git.normalize(fullCommitSha: fullwidthSha256))
    }

    func testValidateGitCommitShaOverride() {
        let baseEnv: [String: SpanAttributeConvertible] = [
            "DD_GIT_REPOSITORY_URL": "https://example.com/repo.git",
            "DD_GIT_BRANCH": "main"
        ]
        func warnings(for sha: String) -> [String] {
            let logger = Mocks.CatchLogger(isDebug: false)
            var env = baseEnv
            env["DD_GIT_COMMIT_SHA"] = sha
            _ = createEnv(env, log: logger)
            return logger.logs.value.filter { $0.contains("DD_GIT_COMMIT_SHA") }
        }

        // Valid 40-char SHA-1 and 64-char SHA-256 produce no warnings
        XCTAssertEqual(warnings(for: "b9f0fb3fdbb94c9d24b2c75b49663122a529e123"), [])
        XCTAssertEqual(warnings(for: "ABCDEF0123456789abcdef0123456789ABCDEF0123456789abcdef0123456789"), [])

        // Short hex (odd and even lengths) warns about length
        let shortOdd = warnings(for: "abc1234")
        XCTAssertEqual(shortOdd.count, 1)
        XCTAssertTrue(shortOdd[0].contains("40 or 64"))

        let shortEven = warnings(for: "abcdef01")
        XCTAssertEqual(shortEven.count, 1)
        XCTAssertTrue(shortEven[0].contains("40 or 64"))

        // Even-length non-hex and non-ASCII fullwidth hex warn about non-hexadecimal string
        let nonHexEven = warnings(for: "not-a-sha!")
        XCTAssertEqual(nonHexEven.count, 1)
        XCTAssertTrue(nonHexEven[0].contains("non-hexadecimal"))

        let fullwidth = warnings(for: String(repeating: "０", count: 40))
        XCTAssertEqual(fullwidth.count, 1)
        XCTAssertTrue(fullwidth[0].contains("non-hexadecimal"))

        // Odd-length non-hex warns about length
        let nonHexOdd = warnings(for: "not-a-sha")
        XCTAssertEqual(nonHexOdd.count, 1)
        XCTAssertTrue(nonHexOdd[0].contains("40 or 64"))

        // Empty value warns about empty value
        let empty = warnings(for: "")
        XCTAssertEqual(empty.count, 1)
        XCTAssertTrue(empty[0].contains("empty value"))
    }

    func testMergeCommitShaOmittedForNonMergeOrInvalidCases() {
        let validMerge = "B9F0FB3FDBb94c9d24b2c75b49663122a529e123"
        let validHead = "724FACA55Efebf66fc15bfccc34577c64c5480bd"

        let cases: [[String: SpanAttributeConvertible]] = [
            // GitHub: head ref instead of merge ref
            ["GITHUB_ACTION": "run", "GITHUB_REF": "refs/pull/42/head", "GITHUB_SHA": validMerge],
            // GitHub: malformed merge refs
            ["GITHUB_ACTION": "run", "GITHUB_REF": "refs/pull//merge", "GITHUB_SHA": validMerge],
            ["GITHUB_ACTION": "run", "GITHUB_REF": "refs/pull/abc/merge", "GITHUB_SHA": validMerge],
            ["GITHUB_ACTION": "run", "GITHUB_REF": "refs/pull/merge", "GITHUB_SHA": validMerge],
            ["GITHUB_ACTION": "run", "GITHUB_REF": "refs/pull/４２/merge", "GITHUB_SHA": validMerge],
            // GitHub: invalid SHA on merge ref
            ["GITHUB_ACTION": "run", "GITHUB_REF": "refs/pull/42/merge", "GITHUB_SHA": "invalid"],
            // Azure: non-PullRequest build reason
            ["TF_BUILD": "True", "BUILD_REASON": "IndividualCI", "BUILD_SOURCEBRANCH": "refs/pull/42/merge",
             "BUILD_SOURCEVERSION": validMerge, "SYSTEM_PULLREQUEST_SOURCECOMMITID": validHead],
            // Azure: PullRequest without merge ref
            ["TF_BUILD": "True", "BUILD_REASON": "PullRequest", "BUILD_SOURCEBRANCH": "refs/heads/feature",
             "BUILD_SOURCEVERSION": validMerge, "SYSTEM_PULLREQUEST_SOURCECOMMITID": validHead],
            // Azure: malformed merge refs
            ["TF_BUILD": "True", "BUILD_REASON": "PullRequest", "BUILD_SOURCEBRANCH": "refs/pull//merge",
             "BUILD_SOURCEVERSION": validMerge, "SYSTEM_PULLREQUEST_SOURCECOMMITID": validHead],
            ["TF_BUILD": "True", "BUILD_REASON": "PullRequest", "BUILD_SOURCEBRANCH": "refs/pull/abc/merge",
             "BUILD_SOURCEVERSION": validMerge, "SYSTEM_PULLREQUEST_SOURCECOMMITID": validHead],
            ["TF_BUILD": "True", "BUILD_REASON": "PullRequest", "BUILD_SOURCEBRANCH": "refs/pull/merge",
             "BUILD_SOURCEVERSION": validMerge, "SYSTEM_PULLREQUEST_SOURCECOMMITID": validHead],
            // Azure: invalid merge SHA
            ["TF_BUILD": "True", "BUILD_REASON": "PullRequest", "BUILD_SOURCEBRANCH": "refs/pull/42/merge",
             "BUILD_SOURCEVERSION": "invalid", "SYSTEM_PULLREQUEST_SOURCECOMMITID": validHead],
            // GitLab: detached MR
            ["GITLAB_CI": "gitlab", "CI_MERGE_REQUEST_IID": "42", "CI_MERGE_REQUEST_EVENT_TYPE": "detached",
             "CI_COMMIT_SHA": validMerge],
            // GitLab: merged_result without MR IID
            ["GITLAB_CI": "gitlab", "CI_MERGE_REQUEST_EVENT_TYPE": "merged_result", "CI_COMMIT_SHA": validMerge],
            // GitLab: non-numeric MR IID
            ["GITLAB_CI": "gitlab", "CI_MERGE_REQUEST_IID": "abc", "CI_MERGE_REQUEST_EVENT_TYPE": "merged_result",
             "CI_COMMIT_SHA": validMerge],
            ["GITLAB_CI": "gitlab", "CI_MERGE_REQUEST_IID": "４２", "CI_MERGE_REQUEST_EVENT_TYPE": "merged_result",
             "CI_COMMIT_SHA": validMerge],
            // GitLab: merged_result with invalid SHA
            ["GITLAB_CI": "gitlab", "CI_MERGE_REQUEST_IID": "42", "CI_MERGE_REQUEST_EVENT_TYPE": "merged_result",
             "CI_COMMIT_SHA": "invalid"],
            // Travis: push event with PR number
            ["TRAVIS": "true", "TRAVIS_EVENT_TYPE": "push", "TRAVIS_PULL_REQUEST": "42", "TRAVIS_COMMIT": validMerge],
            // Travis: non-ASCII fullwidth PR number
            ["TRAVIS": "true", "TRAVIS_EVENT_TYPE": "pull_request", "TRAVIS_PULL_REQUEST": "４２", "TRAVIS_COMMIT": validMerge],
            // Travis: PR event with invalid SHA
            ["TRAVIS": "true", "TRAVIS_EVENT_TYPE": "pull_request", "TRAVIS_PULL_REQUEST": "42",
             "TRAVIS_COMMIT": "invalid"],
            // AppVeyor: missing PR number
            ["APPVEYOR": "true", "APPVEYOR_REPO_PROVIDER": "github", "APPVEYOR_REPO_COMMIT": validMerge,
             "APPVEYOR_PULL_REQUEST_HEAD_COMMIT": validHead],
            // AppVeyor: non-github repo provider
            ["APPVEYOR": "true", "APPVEYOR_REPO_PROVIDER": "gitlab", "APPVEYOR_PULL_REQUEST_NUMBER": "42",
             "APPVEYOR_REPO_COMMIT": validMerge, "APPVEYOR_PULL_REQUEST_HEAD_COMMIT": validHead],
            // AppVeyor: non-ASCII fullwidth PR number
            ["APPVEYOR": "true", "APPVEYOR_REPO_PROVIDER": "github", "APPVEYOR_PULL_REQUEST_NUMBER": "４２",
             "APPVEYOR_REPO_COMMIT": validMerge, "APPVEYOR_PULL_REQUEST_HEAD_COMMIT": validHead],
            // AppVeyor: head SHA equals commit SHA
            ["APPVEYOR": "true", "APPVEYOR_REPO_PROVIDER": "github", "APPVEYOR_PULL_REQUEST_NUMBER": "42",
             "APPVEYOR_REPO_COMMIT": validMerge, "APPVEYOR_PULL_REQUEST_HEAD_COMMIT": validMerge.lowercased()]
        ]

        for envVars in cases {
            let metadata = SpanMetadata(libraryVersion: "1.0", env: createEnv(envVars), capabilities: .libraryCapabilities)
            XCTAssertNil(metadata[string: .allTest, DDCITags.ciGitMergeCommitSha], "Expected nil merge commit for \(envVars)")
        }
    }

    private func createEnv(_ env: [String: SpanAttributeConvertible], log: DatadogSDKTesting.Logger = Log.instance) -> Environment {
        let reader = ProcessEnvironmentReader(environment: env.mapValues { $0.spanAttribute }, infoDictionary: [:])
        let config = Config(env: reader, log: log)
        // Replace the default GithubCIEnvironmentReader with one that has no diagnostic dirs,
        // so it can't pick up a real GitHub runner's job ID when tests run on GitHub Actions.
        let ciReaders: [CIEnvironmentReader] = Environment.ciReaders.map { reader in
            reader is GithubCIEnvironmentReader ? GithubCIEnvironmentReader(diagnosticDirs: []) : reader
        }
        return Environment(config: config, env: reader, log: log, ciReaders: ciReaders)
    }

    private func validateSpec(file: URL, ci: String) throws {
        print("validating \(ci)")
        let data = try Data(contentsOf: file)
        guard let json = try JSONSerialization.jsonObject(with: data, options: []) as? [Any] else {
            throw FixtureError(description: "[FixtureError] JSON serialization failed on file: \(file)")
        }

        try json.forEach { specVal in
            guard let spec = specVal as? [[String: String]] else {
                throw FixtureError(description: "[FixtureError] spec invalid: \(specVal)")
            }
            
            let metadata = SpanMetadata(libraryVersion: "1.0", env: createEnv(spec[0]), capabilities: .libraryCapabilities)

            spec[1].forEach {
                let data = metadata[string: .allTest, $0.key]
                if jsonAttributes.firstIndex(of: $0.key) != nil {
                    XCTAssertTrue(compareJsons(data, $0.value),
                                  "\(ci) > \($0.key): \(data ?? "nil") != \($0.value)")
                } else {
                    XCTAssertEqual(data, $0.value,
                                   "\(ci) > \($0.key): \(data ?? "nil") != \($0.value)")
                }
            }
        }
    }

    private func compareJsons(_ string1: String?, _ string2: String) -> Bool {
        guard let string1 = string1 else { return false }
        if let json1 = try? JSONSerialization.jsonObject(with: string1.utf8Data) as? [String: String],
           let json2 = try? JSONSerialization.jsonObject(with: string2.utf8Data) as? [String: String]
        {
            return json1 == json2
        } else if let json1 = try? JSONSerialization.jsonObject(with: string1.utf8Data) as? [String],
                  let json2 = try? JSONSerialization.jsonObject(with: string2.utf8Data) as? [String]
        {
            return json1.sorted() == json2.sorted()
        } else {
            return false
        }
    }
}

extension DDTestMonitor {
    static func _env_recreate(env: [String: String] = [:], patch: Bool = true) {
        var penv = ProcessInfo.processInfo.environment
        if patch {
            penv.merge(env) { (_, new) in new }
        } else {
            penv = env
        }
        envReader = ProcessEnvironmentReader(environment: penv)
        config = Config(env: envReader, log: Log(env: envReader))
        DDTestMonitor.env = Environment(config: config, env: envReader, log: Log.instance)
    }
}
