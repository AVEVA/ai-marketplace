#!/usr/bin/env pwsh
# Copyright (c) AVEVA.
# SPDX-License-Identifier: MIT
#Requires -Modules Pester

Describe 'XR Documentation Caching SKILL Contract' -Tag 'Unit' {
    BeforeAll {
        $script:RepoRoot = Join-Path $PSScriptRoot '..' '..' '..' '..'
        $script:SkillPath = Join-Path $script:RepoRoot 'plugins' 'aveva-xr' 'skills' 'xr-documentation-caching' 'SKILL.md'
        $script:SkillContent = Get-Content -Raw -LiteralPath $script:SkillPath
    }

    It 'describes both its cache capability and when agents should use it' {
        $script:SkillContent | Should -Match '(?m)^description:\s*This skill provides the reusable mechanics for caching official AVEVA XR Documentation when an XR agent needs to inspect, build, update, verify, or reuse the shared documentation cache\.\r?$'
    }

    It 'defines shared-cache precedence and fallback mechanics' {
        $script:SkillContent.Contains('## Rule Precedence') | Should -BeTrue
        $script:SkillContent.Contains('The shared-cache contract in this skill') | Should -BeTrue
        $script:SkillContent.Contains("The consuming agent's current policy for user consent") | Should -BeTrue
        $script:SkillContent | Should -Not -Match 'originally defined|newer shared-cache|prior agent-local|old agent prompt'
        $script:SkillContent.Contains('## Detailed Abstract Fallback Protocol (Normative)') | Should -BeTrue
        $script:SkillContent.Contains('Use this protocol only after the bootstrap script fails after its allowed retry.') | Should -BeTrue
    }

    It 'defines a shared cache build and update execution contract' {
        $script:SkillContent.Contains('### Cache Build/Update Execution Contract') | Should -BeTrue
        $script:SkillContent.Contains('Run the bootstrap script synchronously and wait for its terminal `STATUS` and exit code in the same turn.') | Should -BeTrue
        $script:SkillContent.Contains('relay its `Sitemap discovery: parsed X/Y parts, Z XR pages found so far` heartbeats and `Progress i/total (updated=.., reused=.., failed=..)` messages exactly as produced.') | Should -BeTrue
        $script:SkillContent.Contains('Until a terminal outcome is available, do not inspect or use cache artifacts, load task documentation, scan bundles or project files, generate task output, or begin the requested work.') | Should -BeTrue
        $script:SkillContent.Contains('After each completed bootstrap attempt, re-apply the Local Cache State Inspection Procedure') | Should -BeTrue
        $script:SkillContent.Contains('`partial`: re-run the bootstrap script exactly once') | Should -BeTrue
        $script:SkillContent.Contains('missing terminal `STATUS`') | Should -BeTrue
    }

    It 'applies the same execution discipline to verify-only completeness checks' {
        $script:SkillContent.Contains('### Verify-Only Execution Discipline') | Should -BeTrue
        $script:SkillContent.Contains('Apply the same execution discipline to a `-VerifyOnly` completeness check.') | Should -BeTrue
        $script:SkillContent.Contains('Run it synchronously and wait for its terminal `VERIFY_COMPLETE` output and exit code in the same turn.') | Should -BeTrue
        $script:SkillContent.Contains('acquires the same bounded shared cache update lock used by build/update before reading cache artifacts') | Should -BeTrue
        $script:SkillContent.Contains('do not inspect or use cache artifacts, load task documentation, scan bundles or project files, generate task output, or begin the requested work.') | Should -BeTrue
        $script:SkillContent.Contains('treat the outcome as `degraded` and do not use it to satisfy a completeness check.') | Should -BeTrue
    }

    It 'retains detailed sitemap and retrieval defaults' {
        $script:SkillContent.Contains('Sitemap part URL pattern: `^https://docs\.aveva\.com/sitemappart/\d+\.xml$`.') | Should -BeTrue
        $script:SkillContent.Contains('satisfying both `^https://docs\.aveva\.com/bundle/xr` and `/page/\d+\.html`') | Should -BeTrue
        $script:SkillContent.Contains('Sitemap and sitemap-part requests use a 180-second timeout; page-content requests use 135 seconds.') | Should -BeTrue
        $script:SkillContent.Contains('Each request has three attempts with bounded exponential backoff.') | Should -BeTrue
        $script:SkillContent.Contains('`discoveryMode=cached_manifest_fallback`') | Should -BeTrue
    }

    It 'retains detailed image, incremental, and resilience behavior' {
        $script:SkillContent.Contains('`img` attributes `src`, `data-src`, `data-original`, `data-image`') | Should -BeTrue
        $script:SkillContent.Contains('`icon`, `logo`, `sprite`, `favicon`, `avatar`, `thumb`') | Should -BeTrue
        $script:SkillContent.Contains('`title-slug` is lowercased; replace non-alphanumeric runs with `-`') | Should -BeTrue
        $script:SkillContent.Contains('Reconcile failed pages once before finalizing') | Should -BeTrue
        $script:SkillContent.Contains('Persist intermediate artifacts often enough to resume without a full rebuild.') | Should -BeTrue
    }

    It 'retains the complete deterministic Markdown conversion and parity rules' {
        $script:SkillContent.Contains('### Per-Page Assembly') | Should -BeTrue
        $script:SkillContent.Contains('### Protected Content') | Should -BeTrue
        $script:SkillContent.Contains('### Block Elements') | Should -BeTrue
        $script:SkillContent.Contains('### Inline Elements and Finalization') | Should -BeTrue
        $script:SkillContent.Contains('`<table>` becomes a GitHub-style table.') | Should -BeTrue
        $script:SkillContent.Contains('`markdownSha256` is the SHA-256 of the assembled Markdown UTF-8 bytes without BOM.') | Should -BeTrue
        $script:SkillContent.Contains('Known limitation: code samples not wrapped in `<pre>` or `<code>`') | Should -BeTrue
    }

    It 'keeps cache classification mechanical and agents policy-owning' {
        $script:SkillContent.Contains('These rules classify cache artifacts only; consuming agents retain all prompting, freshness, and mandatory/optional-cache decisions.') | Should -BeTrue
        $script:SkillContent.Contains('Treat a cache as missing when the manifest is absent') | Should -BeTrue
        $script:SkillContent.Contains('A healthy cache requires `cacheTotal > 0`, `cacheFailed = 0`') | Should -BeTrue
        $script:SkillContent.Contains('Agents retain responsibility for user consent, cache freshness policy, reporting policy') | Should -BeTrue
    }

    It 'preserves the shared local cache state inspection procedure' {
        $script:SkillContent.Contains('## Local Cache State Inspection Procedure') | Should -BeTrue
        $script:SkillContent.Contains('Apply this procedure locally without contacting the sitemap or downloading content.') | Should -BeTrue
        $script:SkillContent.Contains('-File "<skill-root>/scripts/Get-XrDocumentationCacheState.ps1"') | Should -BeTrue
        $script:SkillContent.Contains('Consume the script''s terminal `STATUS`, `IS_USABLE`, `SHARED_ROOT`, `CACHE_DIRECTORY`, `MANIFEST`, `GENERATED_UTC`, `DISCOVERY_MODE`, `CACHE_TOTAL`, `CACHE_FAILED`, and `MISSING_ARTIFACTS` outputs.') | Should -BeTrue
        $script:SkillContent.Contains('`missing`: manifest or page directory is absent.') | Should -BeTrue
        $script:SkillContent.Contains('`invalid`: manifest is malformed, incompatible, or lacks required fields.') | Should -BeTrue
        $script:SkillContent.Contains('`partial`: failed pages or missing Markdown artifacts exist.') | Should -BeTrue
        $script:SkillContent.Contains('`healthy`: at least one valid page is present and all listed page artifacts are healthy.') | Should -BeTrue
        $script:SkillContent.Contains('This procedure does not establish freshness against the live site.') | Should -BeTrue
    }

    It 'gives a deterministic, verifiable formula for the shared cache root and markdownPath resolution' {
        $script:SkillContent.Contains('Resolve this location relative to the current user''s home directory, not relative to this `SKILL.md` or to the installed plugin bundle.') | Should -BeTrue
        $script:SkillContent.Contains('Do not derive this location from this skill''s own file path, from an installed `.agent.md` path, or from the plugin bundle layout.') | Should -BeTrue
        $script:SkillContent.Contains('verify the result by listing that directory') | Should -BeTrue
        $script:SkillContent.Contains('<user-home>/.aveva-xr/xr-documentation-cache/') | Should -BeTrue
        $script:SkillContent.Contains('Resolve the production shared cache root using the Shared Cache Location formula above (the `xr-documentation-cache` subdirectory under `<user-home>/.aveva-xr`).') | Should -BeTrue
        $script:SkillContent.Contains('Resolve each page''s `markdownPath` by joining it with `cacheDirectory`') | Should -BeTrue
        $script:SkillContent.Contains('a bare relative value such as `pages/<file>.md` resolves to `cacheDirectory/pages/<file>.md`') | Should -BeTrue
    }

    It 'requires a full manifest read with a count cross-check before reporting partial' {
        $script:SkillContent.Contains('Read `manifest.json` in its entirety before classifying the cache') | Should -BeTrue
        $script:SkillContent.Contains('On parsing or compatibility failure return `invalid`.') | Should -BeTrue
        $script:SkillContent.Contains('Cross-check the number of parsed `pages` entries against `counters.cacheTotal`; do not compare it with the total file count in `pagesDirectory`') | Should -BeTrue
        $script:SkillContent.Contains('a partial or truncated read undercounts entries and misreports most or all cached pages as missing') | Should -BeTrue
        $script:SkillContent.Contains('well-formed ISO-8601 UTC `generatedUtc`') | Should -BeTrue
        $script:SkillContent.Contains('unique XR documentation page URLs') | Should -BeTrue
    }
}