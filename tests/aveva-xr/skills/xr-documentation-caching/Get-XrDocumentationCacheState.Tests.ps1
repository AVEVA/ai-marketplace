#!/usr/bin/env pwsh
# Copyright (c) AVEVA.
# SPDX-License-Identifier: MIT
#Requires -Modules Pester

BeforeAll {
    $script:RepoRoot = Join-Path $PSScriptRoot '..' '..' '..' '..'
    $script:ScriptPath = Join-Path $script:RepoRoot 'plugins' 'aveva-xr' 'skills' 'xr-documentation-caching' 'scripts' 'Get-XrDocumentationCacheState.ps1'

    $script:TempCacheRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("xr-documentation-cache-state-" + [System.Guid]::NewGuid().ToString())
}

Describe 'Get-XrDocumentationCacheState' -Tag 'Unit' {
    AfterEach {
        Remove-Item -LiteralPath $script:TempCacheRoot -Recurse -Force -ErrorAction SilentlyContinue
    }

    It 'reuses the bootstrap script functions instead of duplicating them' {
        $stateContent = Get-Content -Raw -LiteralPath $script:ScriptPath
        $stateContent.Contains('. (Join-Path $PSScriptRoot ''Bootstrap-XrDocumentationCache.ps1'')') | Should -BeTrue
        $stateContent | Should -Not -Match 'function Read-CompatibleManifest'
        $stateContent | Should -Not -Match 'function Get-CacheInspectionResult'
    }

    It 'reports STATUS=missing without contacting the network when the cache does not exist' {
        $output = & pwsh -NoProfile -File $script:ScriptPath -CacheRoot $script:TempCacheRoot *>&1

        $LASTEXITCODE | Should -Be 0
        ($output -join "`n") | Should -Match 'STATUS=missing'
        ($output -join "`n") | Should -Match 'IS_USABLE=false'
    }

    It 'fails fast when CacheRoot is omitted' {
        $output = & pwsh -NoProfile -NonInteractive -File $script:ScriptPath *>&1

        $LASTEXITCODE | Should -Not -Be 0
        ($output -join "`n") | Should -Match 'CacheRoot'
    }

    It 'reports STATUS=healthy for a compatible manifest with a healthy page artifact' {
        $cacheRoot = Join-Path $script:TempCacheRoot 'cache'
        $pagesRoot = Join-Path $cacheRoot 'pages'
        New-Item -ItemType Directory -Path $pagesRoot -Force | Out-Null
        $pageFileName = 'sample-page.md'
        'sample markdown' | Set-Content -LiteralPath (Join-Path $pagesRoot $pageFileName) -Encoding UTF8

        @{
            generatedUtc = '2026-07-20T00:00:00Z'
            discoveryMode = 'live_sitemap'
            format = 'markdown'
            source = @{ sitemapUrl = 'https://docs.aveva.com/sitemap.xml'; scope = 'bundle/xr/page-html' }
            counters = @{ cacheTotal = 1; cacheUpdated = 1; cacheReused = 0; cacheFailed = 0 }
            pages = @(@{
                url = 'https://docs.aveva.com/bundle/xr/page/1.html'
                title = 'Sample Page'
                lastmod = '2026-07-20T00:00:00Z'
                markdownPath = "pages/$pageFileName"
                markdownSha256 = 'abc123'
                hasRelevantImages = $false
                relevantImageCount = 0
                status = 'ok'
                updatedUtc = '2026-07-20T00:00:00Z'
            })
        } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $cacheRoot 'manifest.json') -Encoding UTF8

        $output = & pwsh -NoProfile -File $script:ScriptPath -CacheRoot $script:TempCacheRoot *>&1

        $LASTEXITCODE | Should -Be 0
        ($output -join "`n") | Should -Match 'STATUS=healthy'
        ($output -join "`n") | Should -Match 'IS_USABLE=true'
        ($output -join "`n") | Should -Match 'CACHE_TOTAL=1'
    }

    It 'accepts failed manifest pages without a markdown path and reports them as partial' {
        $cacheRoot = Join-Path $script:TempCacheRoot 'cache'
        $pagesRoot = Join-Path $cacheRoot 'pages'
        New-Item -ItemType Directory -Path $pagesRoot -Force | Out-Null

        @{
            generatedUtc = '2026-07-20T00:00:00Z'
            discoveryMode = 'cached_manifest_fallback'
            format = 'markdown'
            source = @{ sitemapUrl = 'https://docs.aveva.com/sitemap.xml'; scope = 'bundle/xr/page-html' }
            counters = @{ cacheTotal = 1; cacheUpdated = 0; cacheReused = 0; cacheFailed = 1 }
            pages = @(@{
                url = 'https://docs.aveva.com/bundle/xr/page/1.html'
                title = 'Sample Page'
                lastmod = '2026-07-20T00:00:00Z'
                markdownPath = ''
                markdownSha256 = ''
                hasRelevantImages = $false
                relevantImageCount = 0
                status = 'failed'
                updatedUtc = '2026-07-20T00:00:00Z'
            })
        } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $cacheRoot 'manifest.json') -Encoding UTF8

        $output = & pwsh -NoProfile -File $script:ScriptPath -CacheRoot $script:TempCacheRoot *>&1

        $LASTEXITCODE | Should -Be 0
        ($output -join "`n") | Should -Match 'STATUS=partial'
        ($output -join "`n") | Should -Match 'CACHE_FAILED=1'
        ($output -join "`n") | Should -Match 'MISSING_ARTIFACTS=0'
        ($output -join "`n") | Should -Match 'IS_USABLE=false'
    }

    It 'reports STATUS=invalid for an incompatible manifest' {
        $cacheRoot = Join-Path $script:TempCacheRoot 'cache'
        $pagesRoot = Join-Path $cacheRoot 'pages'
        New-Item -ItemType Directory -Path $pagesRoot -Force | Out-Null
        @{ format = 'unknown' } | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath (Join-Path $cacheRoot 'manifest.json') -Encoding UTF8

        $output = & pwsh -NoProfile -File $script:ScriptPath -CacheRoot $script:TempCacheRoot *>&1

        $LASTEXITCODE | Should -Be 0
        ($output -join "`n") | Should -Match 'STATUS=invalid'
        ($output -join "`n") | Should -Match 'IS_USABLE=false'
    }

    It 'reports STATUS=locked and exits 6 when another process holds the update lock' {
        New-Item -ItemType Directory -Path $script:TempCacheRoot -Force | Out-Null
        $lockPath = Join-Path $script:TempCacheRoot '.cache-update.lock'
        $lockStream = [System.IO.File]::Open($lockPath, [System.IO.FileMode]::OpenOrCreate, [System.IO.FileAccess]::ReadWrite, [System.IO.FileShare]::None)
        try {
            $output = & pwsh -NoProfile -File $script:ScriptPath -CacheRoot $script:TempCacheRoot *>&1

            $LASTEXITCODE | Should -Be 6
            ($output -join "`n") | Should -Match 'STATUS=locked'
        }
        finally {
            $lockStream.Dispose()
        }
    }

    It 'defines only its own classification helper beyond the dot-sourced bootstrap functions' {
        $exitCodes = & {
            . $script:ScriptPath -CacheRoot $script:TempCacheRoot
            [pscustomobject]@{
                Locked  = Get-XrDocumentationCacheStateExitCode -Status 'locked'
                Missing = Get-XrDocumentationCacheStateExitCode -Status 'missing'
            }
        }

        $exitCodes.Locked | Should -Be 6
        $exitCodes.Missing | Should -Be 0
    }
}
