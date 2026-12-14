/*
 * Unless explicitly stated otherwise all files in this repository are licensed under the Apache License Version 2.0.
 * This product includes software developed at Datadog (https://www.datadoghq.com/).
 * Copyright 2020-Present Datadog, Inc.
 */

import Foundation
internal import EventsExporter

internal final class Environment {
    let sourceRoot: String?
    let workspacePath: String?

    let platform: Platform
    let ci: CI?
    var git: Git

    let sessionName: String
    let testCommand: String
    let service: String
    let isUserProvidedService: Bool
    let tiaSwiftTestingEnabled: Bool
    
    var environment: String {
        config.environment ?? (ci != nil ? "ci" : "none")
    }
    
    var tags: [String: String] { config.tags }
    var isCI: Bool { ci != nil }
    
    let env: EnvironmentReader
    
    private let config: Config
    
    init(config: Config, env: EnvironmentReader, log: Logger, ciReaders: [CIEnvironmentReader] = Environment.ciReaders) {
        self.env = env
        self.config = config

        let sourceRootValue: String? = env[.sourcesDir]
        sourceRoot = sourceRootValue

        // Determine whether Swift Testing TIA is enabled for this target.
        // Explicit env var takes precedence; otherwise auto-detect from the test runner config.
        let targetName: String? = Log.measure(name: "env-testBundle") { Bundle.testBundle?.name ?? Bundle.main.name }
        if let explicit = config.tiaSwiftTestingEnabled {
            tiaSwiftTestingEnabled = config.tiaEnabled && explicit
        } else {
            tiaSwiftTestingEnabled = config.tiaEnabled &&
                Log.measure(name: "env-parallelizationDisabled") {
                    ParallelTestRunnerDetector.isParallelizationDisabled(
                        env: env, sourceRoot: sourceRootValue, targetName: targetName
                    )
                }
        }

        /// Device Information
        let runtimeInfo = Log.measure(name: "env-runtimeInfo") { PlatformUtils.getRuntimeInfo() }
        let deviceInfo = Log.measure(name: "env-deviceInfo") { PlatformUtils.getDeviceInfo() }
        let kernelInfo = Log.measure(name: "env-kernelInfo") { PlatformUtils.getKernelInfo() }
        platform = Platform(deviceName: deviceInfo.name,
                            deviceModel: deviceInfo.model,
                            osName: deviceInfo.osName,
                            osArchitecture: deviceInfo.osArchitecture,
                            osVersion: deviceInfo.osVersion,
                            sysname: kernelInfo.sysname,
                            machine: kernelInfo.machine,
                            kernelRelease: kernelInfo.release,
                            kernelVersion: kernelInfo.version,
                            runtimeName: runtimeInfo.runtimeName,
                            runtimeVersion: runtimeInfo.runtimeVersion,
                            languageVersion: runtimeInfo.swiftVersion,
                            localization: PlatformUtils.getLocalization(),
                            vCPUCount: PlatformUtils.getCpuCount())

        let ciInfo = Log.measure(name: "env-ciReaders") {
            ciReaders.reduce(nil) { (ci, reader) -> (ci: CI, git: Git)? in
                guard ci == nil else { return ci }
                let active = Log.measure(name: "env-ci[\(type(of: reader))]") {
                    reader.isActive(env: env)
                }
                guard active else { return nil }
                return Log.measure(name: "env-ci[\(type(of: reader))].read") {
                    reader.read(env: env)
                }
            }
        }
        ci = ciInfo?.ci

        var workspace = ciInfo?.ci.workspacePath
        var git: Git = ciInfo?.git ?? Git()

        // Read git folder information
        let gitInfo: GitInfo?

        #if targetEnvironment(simulator) || os(macOS)
        if let sr = sourceRootValue ?? workspace {
            gitInfo = Log.measure(name: "env-gitInfoAt") { Self.gitInfoAt(startingPath: sr) }
        } else {
            gitInfo = nil
        }
        #else
        gitInfo = nil
        #endif

        if let info = gitInfo {
            if let ciSha = git.commit?.sha, ciSha != info.commit {
                git = git.appending(discrepancy: .init(expectedProvider: .localGit,
                                                        discrepantProvider: .ciProvider,
                                                        type: .commit))
            }
            if let ciRepo = git.repositoryURL, let localRepo = info.repository.flatMap({ URL(string: $0) }),
               ciRepo.absoluteString != localRepo.absoluteString
            {
                git = git.appending(discrepancy: .init(expectedProvider: .localGit,
                                                        discrepantProvider: .ciProvider,
                                                        type: .repository))
            }
            git = git.extended(from: info)
            workspace = workspace ?? CI.expand(path: info.workspacePath, home: env.get(env: "HOME"))
        }
        workspacePath = workspace ?? sourceRoot

        // Ensure git.directory is set, falling back to workspacePath.
        if git.directory == nil {
            git = git.with(directory: workspacePath)
        }

        let overrides = Environment.gitOverrides(env: env)
        let assembledProvider: Telemetry.ShaProvider = gitInfo != nil ? .localGit : .ciProvider
        if let userSha = overrides.commit?.sha, let assembled = git.commit?.sha, userSha != assembled {
            git = git.appending(discrepancy: .init(expectedProvider: .userSupplied,
                                                    discrepantProvider: assembledProvider,
                                                    type: .commit))
        }
        let assembledRepoProvider: Telemetry.ShaProvider = gitInfo != nil ? .localGit : .ciProvider
        if let userRepo = overrides.repositoryURL, let assembled = git.repositoryURL,
           userRepo.absoluteString != assembled.absoluteString
        {
            git = git.appending(discrepancy: .init(expectedProvider: .userSupplied,
                                                    discrepantProvider: assembledRepoProvider,
                                                    type: .repository))
        }
        self.git = git.updated(with: overrides)

        testCommand = "test \(Bundle.testBundle?.name ?? Bundle.main.name)"

        if let sName = config.sessionName {
            sessionName = sName
        } else if let job = ci?.jobName {
            sessionName = "\(job)-\(testCommand)"
        } else {
            sessionName = testCommand
        }

        if let service = config.service {
            self.service = service
            self.isUserProvidedService = true
        } else {
            self.service = git.repositoryName ?? "unknown-swift-repo"
            self.isUserProvidedService = false
        }

        validate(log: log)
    }
    
    var ciAttributes: [String: String] {
        var ciAttributes: [String: String] = [:]
        ciAttributes[DDCITags.ciWorkspacePath] = workspacePath
        guard let ci = self.ci else { return ciAttributes }
        ciAttributes[DDCITags.ciProvider] = ci.provider
        ciAttributes[DDCITags.ciPipelineId] = ci.pipelineId
        ciAttributes[DDCITags.ciPipelineNumber] = ci.pipelineNumber
        ciAttributes[DDCITags.ciPipelineURL] = ci.pipelineURL?.spanAttribute
        ciAttributes[DDCITags.ciPipelineName] = ci.pipelineName
        ciAttributes[DDCITags.ciPipelineDisplayName] = ci.pipelineDisplayName
        ciAttributes[DDCITags.ciNodeName] = ci.nodeName
        ciAttributes[DDCITags.ciNodeLabels] = ci.nodeLabels?.description
        ciAttributes[DDCITags.ciStageName] = ci.stageName
        ciAttributes[DDCITags.ciStageName] = ci.stageName
        ciAttributes[DDCITags.ciJobId] = ci.jobId
        ciAttributes[DDCITags.ciJobName] = ci.jobName
        ciAttributes[DDCITags.ciJobURL] = ci.jobURL?.spanAttribute
        ciAttributes[DDCITags.ciEnvVars] = ci.environment.mapValues { $0.spanAttribute }.jsonValue
        ciAttributes[DDCITags.prNumber] = ci.prNumber
        ciAttributes[DDCITags.ciGitMergeCommitSha] = ci.mergeCommitSha
        return ciAttributes
    }
    
    var gitAttributes: [String: String] {
        guard !config.disableGitInformation else { return [:] }
        var gitAttributes: [String: String] = [:]
        gitAttributes[DDGitTags.gitRepository] = git.repositoryURL?.spanAttribute
        gitAttributes[DDGitTags.gitBranch] = git.branch
        gitAttributes[DDGitTags.gitTag] = git.tag
        gitAttributes[DDGitTags.gitCommitSha] = git.commit?.sha
        gitAttributes[DDGitTags.gitCommitMessage] = git.commit?.message
        gitAttributes[DDGitTags.gitAuthorName] = git.commit?.author?.name
        gitAttributes[DDGitTags.gitAuthorEmail] = git.commit?.author?.email
        gitAttributes[DDGitTags.gitAuthorDate] = git.commit?.author?.date?.spanAttribute
        gitAttributes[DDGitTags.gitCommitterName] = git.commit?.committer?.name
        gitAttributes[DDGitTags.gitCommitterEmail] = git.commit?.committer?.email
        gitAttributes[DDGitTags.gitCommitterDate] = git.commit?.committer?.date?.spanAttribute
        gitAttributes[DDGitTags.gitCommitHeadSha] = git.commitHead?.sha
        gitAttributes[DDGitTags.gitCommitHeadMessage] = git.commitHead?.message
        gitAttributes[DDGitTags.gitCommitHeadAuthorName] = git.commitHead?.author?.name
        gitAttributes[DDGitTags.gitCommitHeadAuthorEmail] = git.commitHead?.author?.email
        gitAttributes[DDGitTags.gitCommitHeadAuthorDate] = git.commitHead?.author?.date?.spanAttribute
        gitAttributes[DDGitTags.gitCommitHeadCommitterName] = git.commitHead?.committer?.name
        gitAttributes[DDGitTags.gitCommitHeadCommitterEmail] = git.commitHead?.committer?.email
        gitAttributes[DDGitTags.gitCommitHeadCommitterDate] = git.commitHead?.committer?.date?.spanAttribute
        gitAttributes[DDGitTags.gitPullRequestBaseBranch] = git.pullRequestBaseBranch?.name
        gitAttributes[DDGitTags.gitPullRequestBaseBranchSha] = git.pullRequestBaseBranch?.sha
        gitAttributes[DDGitTags.gitPullRequestBaseBranchHeadSha] = git.pullRequestBaseBranch?.headSha
        return gitAttributes
    }
    
    var baseConfigurations: [String: String] {
        [DDOSTags.osPlatform: platform.osName,
         DDOSTags.osArchitecture: platform.osArchitecture,
         DDOSTags.osVersion: platform.osVersion,
         DDDeviceTags.deviceName: platform.deviceName,
         DDDeviceTags.deviceModel: platform.deviceModel,
         DDRuntimeTags.runtimeName: platform.runtimeName,
         DDRuntimeTags.runtimeVersion: platform.runtimeVersion,
         DDUISettingsTags.uiSettingsLocalization: platform.localization]
            .merging(config.runtimeTags) { _, override in override }
    }
    
    var baseMetrics: [String: Double] {
        [DDHostTags.hostVCPUCount: Double(platform.vCPUCount)]
    }
    
    private func validate(log: Logger) {
        // Warn on needed git onformation when not present
        if git.commit?.sha == nil {
            log.print("could not find git commit information")
        }
        if git.repositoryURL == nil {
            log.print("could not find git repository information")
        }
        if git.branch == nil && git.tag == nil {
            log.print("could not find git branch or tag information")
        }
        if git.commit?.sha == nil || git.repositoryURL == nil || (git.branch == nil && git.tag == nil) {
            log.print("Please check: https://docs.datadoghq.com/continuous_integration/troubleshooting")
        }
        validateGitOverrides(log: log)
    }
    
    private func validateGitOverrides(log: Logger) {
        guard !config.disableGitInformation else { return }
        if env.has("DD_GIT_REPOSITORY_URL") {
            if let repo = env["DD_GIT_REPOSITORY_URL", String.self] {
                if URL(string: repo) == nil {
                    log.print("DD_GIT_REPOSITORY_URL environment variable was configured with non valid URL")
                }
            } else {
                log.print("DD_GIT_REPOSITORY_URL environment variable was configured with an empty value")
            }
        }
        if env.has("DD_GIT_COMMIT_SHA") {
            if let sha = env["DD_GIT_COMMIT_SHA", String.self] {
                if !Git.isFullCommitSha(sha) {
                    if !sha.allSatisfy({ $0.isASCII && $0.isHexDigit }) {
                        log.print("DD_GIT_COMMIT_SHA environment variable was configured with a non-hexadecimal string")
                    } else {
                        log.print("DD_GIT_COMMIT_SHA environment variable was configured with a value that is not 40 or 64 characters")
                    }
                }
            } else {
                log.print("DD_GIT_COMMIT_SHA environment variable was configured with an empty value")
            }
        }
    }
    
    private static func gitOverrides(env: EnvironmentReader) -> Git {
        let (branch, isTag) = Git.normalize(branchOrTag: env["DD_GIT_BRANCH"])
        return .init(
            repositoryURL: env["DD_GIT_REPOSITORY_URL"],
            branch: isTag ? nil : branch,
            tag: Git.normalize(branchOrTag: env["DD_GIT_TAG"]).0 ?? (isTag ? branch : nil),
            commit: .maybe(sha: env["DD_GIT_COMMIT_SHA"],
                           message: env["DD_GIT_COMMIT_MESSAGE"],
                           author: .maybe(name: env["DD_GIT_COMMIT_AUTHOR_NAME"],
                                          email: env["DD_GIT_COMMIT_AUTHOR_EMAIL"],
                                          date: env["DD_GIT_COMMIT_AUTHOR_DATE"]),
                           committer: .maybe(name: env["DD_GIT_COMMIT_COMMITTER_NAME"],
                                             email: env["DD_GIT_COMMIT_COMMITTER_EMAIL"],
                                             date: env["DD_GIT_COMMIT_COMMITTER_DATE"])),
            commitHead: .maybe(sha: env["DD_GIT_COMMIT_HEAD_SHA"]),
            pullRequestBaseBranch: .maybe(name: Git.normalize(branchOrTag: env["DD_GIT_PULL_REQUEST_BASE_BRANCH"]).0,
                                          sha: env["DD_GIT_PULL_REQUEST_BASE_BRANCH_SHA"])
        )
    }
    
    static func gitInfoAt(startingPath: String) -> GitInfo? {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: startingPath, isDirectory: &isDirectory) else { return nil }
        let directory = isDirectory.boolValue ? startingPath : URL(fileURLWithPath: startingPath).deletingLastPathComponent().path
        return GitInfo(workingDirectory: directory, log: Log.instance)
    }
    
    static func mergeHeadInfo(headSha: String, gitDirectory: String, log: Logger) -> Git? {
        let git = { (cmd: String) -> String? in
            Spawn.output(try: "git -c safe.directory=\"\(gitDirectory)\" -C \"\(gitDirectory)\" \(cmd)", log: log)
        }
        let readHead = { (sha: String) -> (message: String, info: String)? in
            guard let message = git("log -n 1 --format=%B \(sha)"),
                  let info = git("show -s --format='%an%x09%ae%x09%at%x09%cn%x09%ce%x09%ct' \(sha)")
            else {
                return nil
            }
            return (message, info)
        }
        let head: (message: String, info: String)
        if let local = readHead(headSha) {
            head = local
        } else {
            // Unshallow one commit when headSha is not present locally
            guard git("fetch --deepen=1 --update-shallow --filter=blob:none --recurse-submodules=no") != nil,
                  let fetched = readHead(headSha)
            else {
                return nil
            }
            head = fetched
        }
        let fields = head.info.components(separatedBy: "\t")
        guard fields.count >= 6 else { return nil }
        let auhorDate = UInt(fields[2]).map { Date(timeIntervalSince1970: Double($0)) }?.spanAttribute ?? fields[1]
        let commiterDate = UInt(fields[5]).map { Date(timeIntervalSince1970: Double($0)) }?.spanAttribute ?? fields[5]
        return Git(
            commitHead: .init(sha: headSha,
                              message: head.message,
                              author: .init(name: fields[0],
                                            email: fields[1],
                                            date: auhorDate),
                              committer: .init(name: fields[3],
                                               email: fields[4],
                                               date: commiterDate))
        )
    }

    
    /// Reads commit message and author/committer details for the PR head,
    /// falling back to `git fetch` if the commit is not present locally.
    /// Must be called on a background thread — the fallback fetch can take many
    /// seconds on simulators with shallow clones or restricted network access.
    func fetchMergeHeadInfo(log: Logger) {
#if targetEnvironment(simulator) || os(macOS)
        guard let gitDirectory = git.directory, let head = git.commitHead?.sha else { return }
        if let commit = git.commit, head == commit.sha,
           commit.message != nil,
           commit.author?.name != nil, commit.author?.email != nil, commit.author?.date != nil,
           commit.committer?.name != nil, commit.committer?.email != nil, commit.committer?.date != nil {
            git = git.updated(with: Git(commitHead: commit))
            return
        }
        let info = Log.measure(name: "mergeHeadInfo") {
            Self.mergeHeadInfo(headSha: head, gitDirectory: gitDirectory, log: log)
        }
        if let info {
            git = git.updated(with: info)
        }
#endif
    }

    static var ciReaders: [CIEnvironmentReader] {
        return [
            TravisCIEnvironmentReader(), CircleCIEnvironmentReader(), JenkinsCIEnvironmentReader(),
            GitlabCIEnvironmentReader(), AppveyorCIEnvironmentReader(), AzureCIEnvironmentReader(),
            BitbucketCIEnvironmentReader(), GithubCIEnvironmentReader(), BuildkiteCIEnvironmentReader(),
            BitriseCIEnvironmentReader(), XcodeCIEnvironmentReader(), TeamcityCIEnvironmentReader(),
            CodefreshCIEnvironmentReader(), AwsCodePipelineCIEnvironmentReader(),
            AwsCodeBuildCIEnvironmentReader(), BuddyCIEnvironmentReader(), DroneCIEnvironmentReader()
        ]
    }
    
    static var environmentCharset = CharacterSet(
        charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_"
    )
}

internal extension Environment {
    struct Platform: CustomDebugStringConvertible {
        /// Device Information
        let deviceName: String
        let deviceModel: String
        
        /// OS Information
        let osName: String
        let osArchitecture: String
        let osVersion: String
        
        /// Kernel Information
        let sysname: String
        let machine: String
        let kernelRelease: String
        let kernelVersion: String
        
        /// Runtime Information
        let runtimeName: String
        let runtimeVersion: String
        let languageVersion: String
        
        let localization: String
        
        let vCPUCount: Int
        
        var debugDescription: String {
            """
            Platform:
              Device Name: \(deviceName)
              Device Model: \(deviceModel)
              OS Name: \(osName)
              OS Architecture: \(osArchitecture)
              OS Version: \(osVersion)
              System Name: \(sysname)
              Machine: \(machine)
              Kernel Release: \(kernelRelease)
              Kernel Version: \(kernelVersion)
              Runtime Name: \(runtimeName)
              Runtime Version: \(runtimeVersion)
              Language Version: \(languageVersion)
              vCPU Count: \(vCPUCount)
              Localization: \(localization)
            """
        }
    }
}


internal extension Environment {
    struct CI: CustomDebugStringConvertible {
        // ci.provider.name
        let provider: String
        
        // ci.pipeline.*
        let pipelineId: String?
        let pipelineName: String?
        let pipelineDisplayName: String?
        let pipelineNumber: String?
        let pipelineURL: URL?
        
        // ci.stage.name
        let stageName: String?
        
        // ci.job.*
        let jobId: String?
        let jobName: String?
        let jobURL: URL?
        
        // ci.workspace.path
        let workspacePath: String?
        
        // ci.node.*
        let nodeName: String?
        let nodeLabels: [String]?
        
        // pr.number. it's here because it's a PR info
        let prNumber: String?

        // ci.git.merge_commit_sha
        let mergeCommitSha: String?
        
        // additional CI environment properties
        let environment: [String: SpanAttributeConvertible]
        
        init(provider: String, pipelineId: String? = nil, pipelineName: String? = nil,
             pipelineDisplayName: String? = nil,
             pipelineNumber: String? = nil, pipelineURL: URL? = nil, stageName: String? = nil,
             jobId: String? = nil, jobName: String? = nil, jobURL: URL? = nil,
             workspacePath: String? = nil, nodeName: String? = nil, nodeLabels: [String]? = nil,
             prNumber: String? = nil, mergeCommitSha: String? = nil,
             environment: [String: SpanAttributeConvertible] = [:]
        ) {
            self.provider = provider
            self.pipelineId = pipelineId
            self.pipelineName = pipelineName
            self.pipelineDisplayName = pipelineDisplayName
            self.pipelineNumber = pipelineNumber
            self.pipelineURL = pipelineURL
            self.stageName = stageName
            self.jobId = jobId
            self.jobName = jobName
            self.jobURL = jobURL
            self.workspacePath = workspacePath
            self.nodeName = nodeName
            self.nodeLabels = nodeLabels
            self.prNumber = prNumber
            self.mergeCommitSha = Environment.Git.normalize(fullCommitSha: mergeCommitSha)
            self.environment = environment
        }
        
        static func expand(path: String?, home: String?) -> String? {
            guard var path = path else { return nil }
            if path.first == "~" && (path.count == 1 || path[path.index(after: path.startIndex)] == "/") {
                guard let home = home else { return path }
                path.removeFirst()
                path = home + path
            }
            return path
        }
        
        var debugDescription: String {
            """
            CI:
              Provider: \(provider),
              Pipeline ID: \(pipelineId ?? "")
              Pipeline Name: \(pipelineName ?? "")
              Pipeline Display Name: \(pipelineDisplayName ?? "")
              Pipeline Number: \(pipelineNumber ?? "")
              Pipeline URL: \(pipelineURL?.spanAttribute ?? "")
              Stage Name: \(stageName ?? "")
              Job Name: \(jobName ?? "")
              Job URL: \(jobURL?.spanAttribute ?? "")
              Workspace Path: \(workspacePath ?? "")
              Node Name: \(nodeName ?? "")
              Node Labels: \(nodeLabels ?? [])
              Environment: \(environment.map { "\n    \($0.key): \($0.value)" }.joined())
            """
        }
    }
}

internal extension Environment {
    struct Git: CustomDebugStringConvertible {
        struct AuthorInfo: CustomDebugStringConvertible {
            let name: String?
            let email: String?
            let date: String?
            
            init(name: String? = nil, email: String? = nil, date: String? = nil) {
                self.name = name
                self.email = email
                self.date = date
            }
            
            func updated(name: String? = nil, email: String? = nil, date: String? = nil) -> Self {
                .init(name: name ?? self.name, email: email ?? self.email, date: date ?? self.date)
            }
            
            func updated(with info: Self?) -> Self {
                updated(name: info?.name, email: info?.email, date: info?.date)
            }
            
            func extended(name: String? = nil, email: String? = nil, date: String? = nil) -> Self {
                .init(name: self.name ?? name, email: self.email ?? email, date: self.date ?? date)
            }
            
            func extended(from info: Self?) -> Self {
                extended(name: info?.name, email: info?.email, date: info?.date)
            }
            
            var debugDescription: String {
                "(name: \(name ?? ""), email: \(email ?? ""), date: \(date ?? ""))"
            }
            
            static func maybe(name: String? = nil, email: String? = nil, date: String? = nil) -> Self? {
                guard name != nil || email != nil || date != nil else {
                    return nil
                }
                return .init(name: name, email: email, date: date)
            }
        }
        
        struct CommitInfo: CustomDebugStringConvertible {
            let sha: String?
            let message: String?
            let author: AuthorInfo?
            let committer: AuthorInfo?
            
            init(sha: String? = nil, message: String? = nil, author: AuthorInfo? = nil, committer: AuthorInfo? = nil) {
                self.sha = Environment.Git.normalize(commitSha: sha)
                self.message = message
                self.author = author
                self.committer = committer
            }
            
            func updated(sha: String? = nil, message: String? = nil, author: AuthorInfo? = nil, committer: AuthorInfo? = nil) -> Self {
                .init(sha: sha ?? self.sha,
                      message: message ?? self.message,
                      author: self.author?.updated(with: author) ?? author,
                      committer: self.committer?.updated(with: committer) ?? committer)
            }
            
            func updated(with info: Self?) -> Self {
                updated(sha: info?.sha, message: info?.message, author: info?.author, committer: info?.committer)
            }
            
            func extended(sha: String? = nil, message: String? = nil, author: AuthorInfo? = nil, committer: AuthorInfo? = nil) -> Self {
                .init(sha: self.sha ?? sha,
                      message: self.message ?? message,
                      author: self.author?.extended(from: author) ?? author,
                      committer: self.committer?.extended(from: committer) ?? committer)
            }
            
            func extended(from info: Self?) -> Self {
                extended(sha: info?.sha,
                         message: info?.message,
                         author: info?.author,
                         committer: info?.committer)
            }
            
            var debugDescription: String {
                """
                (sha: \(sha ?? ""),
                 message: \(message ?? ""),
                 author: \(author?.debugDescription ?? ""),
                 committer: \(committer?.debugDescription ?? ""))
                """
            }
            
            static func maybe(sha: String? = nil, message: String? = nil, author: AuthorInfo? = nil, committer: AuthorInfo? = nil) -> Self? {
                guard sha != nil || message != nil || author != nil || committer != nil else {
                    return nil
                }
                return .init(sha: sha, message: message, author: author, committer: committer)
            }
        }
        
        struct BaseBranchInfo: CustomDebugStringConvertible {
            let name: String?
            let sha: String?
            let headSha: String?
            
            init(name: String? = nil, sha: String? = nil, headSha: String? = nil) {
                self.name = name
                self.sha = Environment.Git.normalize(commitSha: sha)
                self.headSha = Environment.Git.normalize(commitSha: headSha)
            }
            
            func updated(name: String? = nil, sha: String? = nil, headSha: String? = nil) -> Self {
                .init(name: name ?? self.name, sha: sha ?? self.sha, headSha: headSha ?? self.headSha)
            }
            
            func updated(with info: Self?) -> Self {
                updated(name: info?.name, sha: info?.sha, headSha: info?.headSha)
            }
            
            var debugDescription: String {
                "(name: \(name ?? ""), sha: \(sha ?? ""), headSha: \(headSha ?? ""))"
            }
            
            static func maybe(name: String? = nil, sha: String? = nil, headSha: String? = nil) -> Self? {
                guard sha != nil || name != nil || headSha != nil else {
                    return nil
                }
                return .init(name: name, sha: sha, headSha: headSha)
            }
        }
        
        // Path to the git working tree (parent of .git). Used for `git -C` and
        // `-c safe.directory=<path>` so commands target the repo regardless of cwd.
        let directory: String?

        // git.*
        let repositoryURL: URL?
        let branch: String?
        let tag: String?

        /// Branch reported by the CI provider. Retained for branch exclusion policy,
        /// independently of the selected Git metadata source (not reported as a tag).
        let ciBranch: String?

        // git.commit.*
        let commit: CommitInfo?

        // git.commit.head.*
        let commitHead: CommitInfo?

        // git.pull_request.*
        let pullRequestBaseBranch: BaseBranchInfo?

        /// SHA / repository-URL mismatches found while assembling git info from
        /// multiple providers (CI env, local .git folder, user DD_GIT_* overrides).
        let discrepancies: [ShaDiscrepancy]

        var repositoryName: String? {
            repositoryURL?.deletingPathExtension().lastPathComponent
        }

        /// Whether all providers agreed (no discrepancies found).
        var shaMatched: Bool { discrepancies.isEmpty }

        struct ShaDiscrepancy {
            let expectedProvider: Telemetry.ShaProvider
            let discrepantProvider: Telemetry.ShaProvider
            let type: Telemetry.ShaDiscrepancyType
        }

        init(directory: String? = nil,
             repositoryURL: URL? = nil, branch: String? = nil, tag: String? = nil, ciBranch: String? = nil,
             commit: CommitInfo? = nil, commitHead: CommitInfo? = nil,
             pullRequestBaseBranch: BaseBranchInfo? = nil,
             discrepancies: [ShaDiscrepancy] = [])
        {
            self.directory = directory
            self.repositoryURL = repositoryURL
            self.branch = branch
            self.tag = tag
            self.ciBranch = ciBranch
            self.commit = commit
            self.commitHead = commitHead
            self.pullRequestBaseBranch = pullRequestBaseBranch
            self.discrepancies = discrepancies
        }

        func with(directory: String?) -> Git {
            Git(
                directory: directory ?? self.directory,
                repositoryURL: repositoryURL,
                branch: branch,
                tag: tag,
                ciBranch: ciBranch,
                commit: commit,
                commitHead: commitHead,
                pullRequestBaseBranch: pullRequestBaseBranch,
                discrepancies: discrepancies
            )
        }

        func appending(discrepancy: ShaDiscrepancy) -> Git {
            Git(
                directory: directory,
                repositoryURL: repositoryURL,
                branch: branch,
                tag: tag,
                ciBranch: ciBranch,
                commit: commit,
                commitHead: commitHead,
                pullRequestBaseBranch: pullRequestBaseBranch,
                discrepancies: discrepancies + [discrepancy]
            )
        }

        func extended(from info: GitInfo) -> Git {
            let infoCommit = CommitInfo(
                sha: info.commit,
                message: info.commitMessage,
                author: .maybe(name: info.authorName, email: info.authorEmail, date: info.authorDate),
                committer: .maybe(name: info.committerName, email: info.committerEmail, date: info.committerDate)
            )
            return Git(
                directory: info.workspacePath,
                repositoryURL: info.repository.flatMap { URL(string: $0) },
                branch: info.branch,
                tag: info.tag,
                ciBranch: ciBranch,
                commit: infoCommit,
                commitHead: commitHead,
                pullRequestBaseBranch: pullRequestBaseBranch,
                discrepancies: discrepancies
            )
        }

        func updated(with info: Git) -> Git {
            let commitChanged = info.commit?.sha != nil && info.commit?.sha != commit?.sha
            return Git(
                directory: info.directory ?? directory,
                repositoryURL: info.repositoryURL ?? repositoryURL,
                branch: info.branch ?? branch,
                tag: info.tag ?? (commitChanged ? nil : tag),
                ciBranch: info.ciBranch ?? ciBranch,
                commit: commitChanged ? info.commit : (commit?.updated(with: info.commit) ?? info.commit),
                commitHead: commitHead?.updated(with: info.commitHead) ?? info.commitHead,
                pullRequestBaseBranch: pullRequestBaseBranch?.updated(with: info.pullRequestBaseBranch) ?? info.pullRequestBaseBranch,
                discrepancies: discrepancies
            )
        }
        
        static func isFullCommitSha(_ value: String?) -> Bool {
            guard let value, value.count == 40 || value.count == 64 else { return false }
            return value.isHexNumber
        }

        static func normalize(commitSha value: String?) -> String? {
            guard let value else { return nil }
            return isFullCommitSha(value) ? value.lowercased() : value
        }

        static func normalize(fullCommitSha value: String?) -> String? {
            guard let value, isFullCommitSha(value) else { return nil }
            return value.lowercased()
        }

        static func normalize(branchOrTag value: String?) -> (String?, Bool) {
            guard var result = value else { return (nil, false) }
            let isTag = result.contains("/tags/") || result.hasPrefix("tags/") || result.contains("/tag/") || result.hasPrefix("tag/")
            if result.hasPrefix("/") {
                result = String(result.dropFirst("/".count))
            }
            if result.hasPrefix("refs/") {
                result = String(result.dropFirst("refs/".count))
            }
            if result.hasPrefix("heads/") {
                result = String(result.dropFirst("heads/".count))
            }
            if result.hasPrefix("origin/") {
                result = String(result.dropFirst("origin/".count))
            }
            if result.hasPrefix("tags/") {
                result = String(result.dropFirst("tags/".count))
            }
            if result.hasPrefix("tag/") {
                result = String(result.dropFirst("tag/".count))
            }
            return (result, isTag)
        }
        
        var debugDescription: String {
            """
            GIT:
              Directory: \(directory ?? "")
              Repository Name: \(repositoryName ?? "")
              Repository URL: \(repositoryURL?.spanAttribute ?? "")
              Branch: \(branch ?? "")
              Tag: \(tag ?? "")
              CI Branch: \(ciBranch ?? "")
              Commit: \(commit?.debugDescription ?? "")
              CommitHead: \(commitHead?.debugDescription ?? "")
              Pull Request Base Branch: \(pullRequestBaseBranch?.debugDescription ?? "")
            """
        }
    }
}

extension Environment: CustomDebugStringConvertible {
    var debugDescription: String {
        """
        Source Root: \(sourceRoot ?? "nil")
        Workspace: \(workspacePath ?? "nil")
        \(platform)
        \(ci?.debugDescription ?? "CI: nil")
        \(git)
        Attributes:
        CI: \(ciAttributes.map { "\n  \($0.key): \($0.value)" }.joined())
        GIT: \(gitAttributes.map { "\n  \($0.key): \($0.value)" }.joined())
        """
    }
}

