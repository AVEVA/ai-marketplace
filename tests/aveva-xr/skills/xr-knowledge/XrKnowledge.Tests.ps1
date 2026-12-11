#!/usr/bin/env pwsh
# Copyright (c) AVEVA.
# SPDX-License-Identifier: MIT
#Requires -Modules Pester
Describe 'XR Knowledge Skill' -Tag 'Unit' {
    BeforeAll {
        $script:RepoRoot = Join-Path $PSScriptRoot '..' '..' '..' '..'
        $script:SkillRoot = Join-Path $script:RepoRoot 'plugins' 'aveva-xr' 'skills' 'xr-knowledge'
        $script:SkillPath = Join-Path $script:SkillRoot 'SKILL.md'
        $script:ReadmePath = Join-Path $script:SkillRoot 'README.md'
        $script:BundlesPath = Join-Path $script:SkillRoot 'references' 'xr_bundles.md'
        $script:ProjectReferencePath = Join-Path $script:SkillRoot 'references' 'xr_project.md'
    }

    It 'has no broken XR Expert launcher reference' {
        (Join-Path $script:SkillRoot 'references' 'launch_xrviewer.bat') | Should -Not -Exist
        $skillMarkdown = (Get-ChildItem -LiteralPath $script:SkillRoot -Filter '*.md' -File -Recurse |
            ForEach-Object { Get-Content -Raw -LiteralPath $_.FullName }) -join "`n"

        $skillMarkdown | Should -Not -Match 'launch_xrviewer\.bat'
    }

    It 'maps project framework versions to absolute runtime paths' {
        $bundlesContent = Get-Content -Raw -LiteralPath $script:BundlesPath
        $projectContent = Get-Content -Raw -LiteralPath $script:ProjectReferencePath

        $bundlesContent.Contains('`C:\AVEVA\XR\Bundle`') | Should -BeTrue
        $bundlesContent.Contains('<Framework currentVersion="...">') | Should -BeTrue
        $bundlesContent.Contains('<XR Bundle root>\Runtime\XR_<Framework.currentVersion>\Apps\xrviewer\XRViewer.exe') | Should -BeTrue
        $bundlesContent.Contains('identify the latest available versioned Runtime and its absolute `XRViewer.exe` path') | Should -BeTrue
        $bundlesContent.Contains('Do not silently substitute a different Runtime without the user''s explicit approval') | Should -BeTrue
        $bundlesContent | Should -Not -Match '\./AVEVA'
        $projectContent.Contains('Runtime/XR_<Framework.currentVersion>') | Should -BeTrue
        $projectContent.Contains('official documentation for that framework version') | Should -BeTrue
    }

    It 'treats official AVEVA XR Documentation as authoritative' {
        $skillContent = Get-Content -Raw -LiteralPath $script:SkillPath

        $skillContent | Should -Match 'https://docs\.aveva\.com/bundle/xr'
        $skillContent | Should -Match 'Official AVEVA XR documentation is authoritative for the version it\s+documents'
        $skillContent | Should -Match 'Treat non-AVEVA web content as supplementary only'
        $skillContent | Should -Not -Match 'Do not treat external web content as a source of truth'
    }
}