/*
 * Unless explicitly stated otherwise all files in this repository are licensed under the Apache License Version 2.0.
 * This product includes software developed at Datadog (https://www.datadoghq.com/).
 * Copyright 2020-Present Datadog, Inc.
 */

import Foundation

internal struct AzureCIEnvironmentReader: CIEnvironmentReader {
    func isActive(env: any EnvironmentReader) -> Bool { env["TF_BUILD"] ?? "" != "" }
    
    func read(env: any EnvironmentReader) -> (ci: Environment.CI, git: Environment.Git) {
        let pipelineId = env["BUILD_BUILDID", String.self]
        let foundationServerUri = env["SYSTEM_TEAMFOUNDATIONSERVERURI"] ?? ""
        let teamProjectId = env["SYSTEM_TEAMPROJECTID"] ?? ""
        let pipelineURL = "\(foundationServerUri)\(teamProjectId)/_build/results?buildId=\(pipelineId ?? "")"
        
        let jobId = env["SYSTEM_JOBID"] ?? ""
        let taskId = env["SYSTEM_TASKINSTANCEID"] ?? ""
        let sourceBranch: String? = env["BUILD_SOURCEBRANCH"]
        let branch: String? = env["SYSTEM_PULLREQUEST_SOURCEBRANCH"] ?? sourceBranch
        let prHeadSha: String? = env["SYSTEM_PULLREQUEST_SOURCECOMMITID"]
        let buildReason: String? = env["BUILD_REASON"]
        let mergeCommitSha: String? =
            buildReason == "PullRequest" && isPullRequestMergeRef(sourceBranch)
                ? env["BUILD_SOURCEVERSION", String.self]
                : nil
   
        var environment = [String: SpanAttributeConvertible]()
        environment["SYSTEM_TEAMPROJECTID"] = env["SYSTEM_TEAMPROJECTID", String.self]
        environment["BUILD_BUILDID"] = env["BUILD_BUILDID", String.self]
        environment["SYSTEM_JOBID"] = env["SYSTEM_JOBID", String.self]
        
        return (
            ci: .init(
                provider: "azurepipelines",
                pipelineId: pipelineId,
                pipelineName: env["BUILD_DEFINITIONNAME"],
                pipelineNumber: env["BUILD_BUILDID"],
                pipelineURL: URL(string: pipelineURL),
                stageName: env["SYSTEM_STAGEDISPLAYNAME"],
                jobId: jobId,
                jobName: env["SYSTEM_JOBDISPLAYNAME"],
                jobURL: URL(string: pipelineURL + "&view=logs&j=\(jobId)&t=\(taskId)"),
                workspacePath: expand(path: env["BUILD_SOURCESDIRECTORY"], env: env),
                prNumber: env["SYSTEM_PULLREQUEST_PULLREQUESTNUMBER"],
                mergeCommitSha: mergeCommitSha,
                environment: environment
            ),
            git: .init(
                repositoryURL: env["SYSTEM_PULLREQUEST_SOURCEREPOSITORYURI"] ?? env["BUILD_REPOSITORY_URI"],
                branch: normalize(branch: branch),
                tag: normalize(tag: branch),
                ciBranch: normalize(branch: branch),
                commit: .maybe(sha: prHeadSha ?? env["BUILD_SOURCEVERSION"],
                               message: env["BUILD_SOURCEVERSIONMESSAGE"],
                               author: .maybe(name: env["BUILD_REQUESTEDFORID"],
                                              email: env["BUILD_REQUESTEDFOREMAIL"])),
                commitHead: .maybe(sha: prHeadSha),
                pullRequestBaseBranch: .maybe(name: normalize(branch: env["SYSTEM_PULLREQUEST_TARGETBRANCH"]))
            )
        )
    }
}
