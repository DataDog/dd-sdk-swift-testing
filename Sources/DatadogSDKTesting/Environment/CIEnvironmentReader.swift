/*
 * Unless explicitly stated otherwise all files in this repository are licensed under the Apache License Version 2.0.
 * This product includes software developed at Datadog (https://www.datadoghq.com/).
 * Copyright 2020-Present Datadog, Inc.
 */

import Foundation

internal protocol CIEnvironmentReader {
    func isActive(env: any EnvironmentReader) -> Bool
    func read(env: any EnvironmentReader) -> (ci: Environment.CI, git: Environment.Git)
}

extension CIEnvironmentReader {
    @inlinable
    func expand(path: String?, env: any EnvironmentReader) -> String? {
        Environment.CI.expand(path: path, home: env.get(env: "HOME"))
    }
    
    @inlinable
    func normalize(branchOrTag value: String?) -> (String?, Bool) {
        Environment.Git.normalize(branchOrTag: value)
    }
    
    @inlinable
    func normalize(branch value: String?) -> String? {
        let (branch, isTag) = normalize(branchOrTag: value)
        return branch.flatMap { isTag ? nil : $0 }
    }
    
    @inlinable
    func normalize(tag value: String?) -> String? {
        let (branch, isTag) = normalize(branchOrTag: value)
        return branch.flatMap { isTag ? $0 : nil }
    }

    @inlinable
    func isPullRequestMergeRef(_ ref: String?) -> Bool {
        guard let ref, ref.hasPrefix("refs/pull/"), ref.hasSuffix("/merge") else { return false }
        let prefixCount = "refs/pull/".count
        let suffixCount = "/merge".count
        guard ref.count > prefixCount + suffixCount else { return false }
        let number = ref.dropFirst(prefixCount).dropLast(suffixCount)
        return number.utf8.allSatisfy { $0 >= 48 && $0 <= 57 }
    }

    @inlinable
    func isNumericPullRequestNumber(_ value: String?) -> Bool {
        guard let value, !value.isEmpty else { return false }
        return value.utf8.allSatisfy { $0 >= 48 && $0 <= 57 }
    }
}
