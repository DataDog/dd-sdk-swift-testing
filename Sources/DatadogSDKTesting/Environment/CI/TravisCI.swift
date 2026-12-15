/*
 * Unless explicitly stated otherwise all files in this repository are licensed under the Apache License Version 2.0.
 * This product includes software developed at Datadog (https://www.datadoghq.com/).
 * Copyright 2020-Present Datadog, Inc.
 */

import Foundation

internal struct TravisCIEnvironmentReader: CIEnvironmentReader {
    func isActive(env: any EnvironmentReader) -> Bool { env["TRAVIS"] ?? "" != "" }
    
    func read(env: any EnvironmentReader) -> (ci: Environment.CI, git: Environment.Git) {
        let repositoryEnv: String? = env["TRAVIS_PULL_REQUEST_SLUG"] ?? env["TRAVIS_REPO_SLUG"]
        let isPullRequest = env["TRAVIS_EVENT_TYPE", String.self] == "pull_request"
        let prNumber: String? = isPullRequest ? env["TRAVIS_PULL_REQUEST", String.self] : nil
        let branch = normalize(branch: env["TRAVIS_PULL_REQUEST_BRANCH"] ?? env["TRAVIS_BRANCH"])
        let prBranch = isPullRequest ? normalize(branch: env["TRAVIS_BRANCH"]) : nil
        let commitSha: String? = env["TRAVIS_COMMIT"]
        let mergeCommitSha: String? = isPullRequest && isNumericPullRequestNumber(prNumber)
            ? commitSha
            : nil
        
        return (
            ci: .init(
                provider: "travisci",
                pipelineId: env["TRAVIS_BUILD_ID"],
                pipelineName: repositoryEnv,
                pipelineNumber: env["TRAVIS_BUILD_NUMBER"],
                pipelineURL: env["TRAVIS_BUILD_WEB_URL"],
                jobURL: env["TRAVIS_JOB_WEB_URL"],
                workspacePath: expand(path: env["TRAVIS_BUILD_DIR"], env: env),
                prNumber: prNumber,
                mergeCommitSha: mergeCommitSha
            ),
            git: .init(
                repositoryURL: repositoryEnv.flatMap { URL(string: "https://github.com/\($0).git") },
                branch: branch,
                tag: normalize(tag: env["TRAVIS_TAG"]),
                ciBranch: branch,
                commit: .maybe(sha: commitSha, message: env["TRAVIS_COMMIT_MESSAGE"]),
                commitHead: isPullRequest ? .maybe(sha: env["TRAVIS_PULL_REQUEST_SHA"]) : nil,
                pullRequestBaseBranch: .maybe(name: prBranch)
            )
        )
    }
}
