#!/usr/bin/env pwsh
# Copyright (c) AVEVA.
# SPDX-License-Identifier: MIT
#Requires -Modules Pester

BeforeAll {
    $script:RepoRoot = Join-Path $PSScriptRoot '..' '..' '..' '..'
    $script:ScriptPath = Join-Path $script:RepoRoot 'plugins' 'aveva-xr' 'skills' 'xr-documentation-caching' 'scripts' 'Bootstrap-XrDocumentationCache.ps1'
    $script:ScriptAst = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)

    $script:TempCacheRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("xr-documentation-cache-" + [System.Guid]::NewGuid().ToString())
    . $script:ScriptPath -CacheRoot $script:TempCacheRoot -MaxAttempts 1
}

Describe 'Bootstrap-XrDocumentationCache' -Tag 'Unit' {

    It 'maps public documentation pages to the extractable backend content endpoint' {
        Resolve-PageFetchUrl 'https://docs.aveva.com/bundle/xr-bridge/page/1068664.html' |
            Should -Be 'https://docs-be.aveva.com/bundle/xr-bridge/page/1068664.html'
    }

    It 'removes only cache artifacts from a different documentation source' {
        $sharedRoot = Join-Path ([System.IO.Path]::GetTempPath()) ([System.Guid]::NewGuid().ToString())
        $cacheRoot = Join-Path $sharedRoot 'cache'
        $pagesRoot = Join-Path $cacheRoot 'pages'
        $manifestPath = Join-Path $cacheRoot 'manifest.json'
        $lifecycleRoot = Join-Path $sharedRoot 'lifecycle'
        New-Item -ItemType Directory -Path $pagesRoot -Force | Out-Null
        New-Item -ItemType Directory -Path $lifecycleRoot -Force | Out-Null
        'Zoomin logo stub' | Set-Content -LiteralPath (Join-Path $pagesRoot 'zoomin-logo.md') -Encoding UTF8
        'preserve me' | Set-Content -LiteralPath (Join-Path $lifecycleRoot 'summary.txt') -Encoding UTF8
        @{ format = 'markdown'; source = @{ sitemapUrl = 'https://aveva-dev.zoominsoftware.io/sitemap.xml'; scope = 'bundle/xr-help-test/page-html' } } |
            ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $manifestPath -Encoding UTF8
        $script:SitemapUrl = 'https://docs.aveva.com/sitemap.xml'
        $script:SourceScope = 'bundle/xr/page-html'

        try {
            Clear-IncompatibleSourceCache -CacheRoot $cacheRoot

            (Test-Path -LiteralPath $cacheRoot) | Should -BeFalse
            (Test-Path -LiteralPath (Join-Path $lifecycleRoot 'summary.txt')) | Should -BeTrue
        }
        finally {
            Remove-Item -LiteralPath $sharedRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'requires an explicit CacheRoot and does not derive one from its own script location' {
        { Resolve-XrDocumentationCacheRoot } | Should -Throw '*CacheRoot is required*'
        { Resolve-XrDocumentationCacheRoot } | Should -Throw '*<user-home>/.aveva-xr/xr-documentation-cache*'
    }

    It 'resolves the exact CacheRoot a caller supplies' {
        (Resolve-XrDocumentationCacheRoot -CacheRoot $script:TempCacheRoot) | Should -Be ([System.IO.Path]::GetFullPath($script:TempCacheRoot))
    }

    It 'writes an optional lifecycle summary after recreating its runtime directory' {
        $cacheRoot = Join-Path ([System.IO.Path]::GetTempPath()) ([System.Guid]::NewGuid().ToString())
        $lifecycleRoot = Join-Path $cacheRoot 'lifecycle'

        try {
            $summaryPath = Write-LifecycleSummary -LifecycleRoot $lifecycleRoot -Stamp '20260729_000000' -Lines @('CACHE_TOTAL=1')

            (Test-Path -LiteralPath $summaryPath) | Should -BeTrue
            (Get-Content -Raw -LiteralPath $summaryPath) | Should -Match 'CACHE_TOTAL=1'
        }
        finally {
            Remove-Item -LiteralPath $cacheRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'replaces manifest content atomically within the cache directory' {
        $cacheRoot = Join-Path ([System.IO.Path]::GetTempPath()) ([System.Guid]::NewGuid().ToString())
        $manifestPath = Join-Path $cacheRoot 'manifest.json'

        try {
            New-Item -ItemType Directory -Path $cacheRoot -Force | Out-Null
            'old manifest' | Set-Content -LiteralPath $manifestPath -Encoding UTF8

            Write-Utf8FileAtomically -Path $manifestPath -Content 'new manifest'

            (Get-Content -Raw -LiteralPath $manifestPath) | Should -Be 'new manifest'
            @(Get-ChildItem -LiteralPath $cacheRoot -File).Count | Should -Be 1
            (Get-Item -LiteralPath $manifestPath).Name | Should -Be 'manifest.json'
        }
        finally {
            Remove-Item -LiteralPath $cacheRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'retains only the newest three lifecycle summaries after a successful update' {
        $lifecycleRoot = Join-Path $script:TempCacheRoot 'lifecycle'
        New-Item -ItemType Directory -Force -Path $lifecycleRoot | Out-Null
        foreach ($index in 1..4) {
            $path = Join-Path $lifecycleRoot ("cache_lifecycle_summary_2026080{0}_000000.txt" -f $index)
            "summary-$index" | Set-Content -LiteralPath $path -Encoding UTF8
            (Get-Item -LiteralPath $path).LastWriteTimeUtc = [datetime]::Parse("2026-08-0${index}T00:00:00Z")
        }

        Clear-OldLifecycleSummaries -LifecycleRoot $lifecycleRoot

        @(Get-ChildItem -LiteralPath $lifecycleRoot -File -Filter 'cache_lifecycle_summary_*.txt').Count | Should -Be 3
        (Test-Path -LiteralPath (Join-Path $lifecycleRoot 'cache_lifecycle_summary_20260801_000000.txt')) | Should -BeFalse
    }

    It 'uses slow-network timeout defaults for sitemap and page requests' {
        $parameterDefaults = @{}
        foreach ($parameter in $script:ScriptAst.ParamBlock.Parameters) {
            $parameterDefaults[$parameter.Name.VariablePath.UserPath] = [string]$parameter.DefaultValue
        }

        $parameterDefaults['SitemapTimeoutSec'] | Should -Be '180'
        $parameterDefaults['PageTimeoutSec'] | Should -Be '135'
        $parameterDefaults['MaxAttempts'] | Should -Be '3'
    }

    It 'rejects a non-positive MaxAttempts value during parameter binding' {
        $output = & pwsh -NoProfile -File $script:ScriptPath -CacheRoot $script:TempCacheRoot -MaxAttempts 0 2>&1

        $LASTEXITCODE | Should -Not -Be 0
        ($output -join "`n") | Should -Match 'MaxAttempts|minimum allowed range'
    }

    It 'defines an in-process bootstrap entry point for deterministic testing' {
        $entryPoint = $script:ScriptAst.Find({
            param($node)
            $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Invoke-DocsCacheBootstrap'
        }, $true)

        $entryPoint | Should -Not -BeNullOrEmpty
    }

    It 'emits sitemap discovery progress after every processed sitemap part' {
        $script:FetchContent = {
            param($Uri, $TimeoutSec)
            return '<urlset></urlset>'
        }
        $script:SitemapTimeoutSec = 1

        $records = @(Get-UrlMap @('part-one.xml', 'part-two.xml', 'part-three.xml') 6>&1)
        $heartbeats = @($records | Where-Object {
            $_ -is [System.Management.Automation.InformationRecord] -and $_.MessageData -like 'Sitemap discovery:*'
        })

        $heartbeats.Count | Should -Be 3
        $heartbeats[-1].MessageData | Should -Match 'parsed 3/3 parts'
    }

    It 'treats a failed sitemap part as incomplete discovery' {
        $script:FetchContent = {
            param($Uri, $TimeoutSec)

            if ($Uri -eq 'part-one.xml') {
                return '<urlset><url><loc>https://docs.aveva.com/bundle/xr/page/1.html</loc></url></urlset>'
            }

            throw 'Sitemap part unavailable'
        }
        $script:SitemapTimeoutSec = 1

        { Get-UrlMap @('part-one.xml', 'part-two.xml') } |
            Should -Throw '*Sitemap discovery incomplete*'
    }

    It 'excludes sitemap URLs the shared page-URL validator would reject' {
        $script:FetchContent = {
            param($Uri, $TimeoutSec)
            return '<urlset>' +
                '<url><loc>https://docs.aveva.com/bundle/xr/page/1.html</loc></url>' +
                '<url><loc>https://docs.aveva.com/bundle/xr/extra/page/2.html</loc></url>' +
                '</urlset>'
        }
        $script:SitemapTimeoutSec = 1

        $urlMap = Get-UrlMap @('part-one.xml') 6>$null

        $urlMap.Keys | Should -Be @('https://docs.aveva.com/bundle/xr/page/1.html')
        (Test-XrDocumentationPageUrl 'https://docs.aveva.com/bundle/xr/extra/page/2.html') | Should -BeFalse
    }

    Context 'when converting HTML tables' {
        BeforeAll {
            foreach ($functionName in @('Convert-InlineHtml', 'Convert-HtmlTable')) {
                $functionAst = $script:ScriptAst.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $functionName }, $true)
                . ([scriptblock]::Create($functionAst.Extent.Text))
            }
        }

        It 'escapes pipes in normalized table cell text' {
            $markdown = Convert-HtmlTable '<table><tr><th>Header</th></tr><tr><td><strong>A</strong> | B &amp; C</td></tr></table>'

            $markdown | Should -Match ([regex]::Escape('| **A** \| B & C |'))
        }
    }

    AfterEach {
        Remove-Item -LiteralPath $script:TempCacheRoot -Recurse -Force -ErrorAction SilentlyContinue
    }

    It 'uses the supplied cache root when invoked as a script' {
        $output = & pwsh -NoProfile -File $script:ScriptPath -CacheRoot $script:TempCacheRoot -UseCachedManifest *>&1

        $LASTEXITCODE | Should -Be 1
        ($output -join "`n") | Should -Match ([regex]::Escape("CACHE_ROOT=$script:TempCacheRoot"))
    }

    It 'preserves cache freshness and reports degraded status when using cached manifest URLs' {
        $expectedCacheRoot = $script:TempCacheRoot
        $cacheRoot = Join-Path $expectedCacheRoot 'cache'
        $pagesRoot = Join-Path $cacheRoot 'pages'
        New-Item -ItemType Directory -Path $pagesRoot -Force | Out-Null

        $pageFileName = 'sample-page.md'
        $pagePath = Join-Path $pagesRoot $pageFileName
        'sample markdown' | Set-Content -Path $pagePath -Encoding UTF8

        @{
            generatedUtc = '2026-07-20T00:00:00Z'
            discoveryMode = 'live_sitemap'
            format = 'markdown'
            source = @{
                sitemapUrl = 'https://docs.aveva.com/sitemap.xml'
                scope = 'bundle/xr/page-html'
            }
            counters = @{
                cacheTotal = 1
                cacheUpdated = 0
                cacheReused = 1
                cacheFailed = 0
            }
            pages = @(
                @{
                    url = 'https://docs.aveva.com/bundle/xr/page/1.html'
                    title = 'Sample Page'
                    lastmod = '2026-07-20T00:00:00Z'
                    markdownPath = "pages/$pageFileName"
                    markdownSha256 = 'abc123'
                    hasRelevantImages = $false
                    relevantImageCount = 0
                    status = 'ok'
                    updatedUtc = '2026-07-20T00:00:00Z'
                }
            )
        } | ConvertTo-Json -Depth 5 | Set-Content -Path (Join-Path $cacheRoot 'manifest.json') -Encoding UTF8

        $output = & pwsh -NoProfile -File $script:ScriptPath -CacheRoot $expectedCacheRoot -UseCachedManifest *>&1

        $LASTEXITCODE | Should -Be 0
        ($output -join "`n") | Should -Match ([regex]::Escape("CACHE_ROOT=$expectedCacheRoot"))
        ($output -join "`n") | Should -Match 'CACHE_REUSED=1'
        ($output -join "`n") | Should -Match 'STATUS=success_degraded'

        $manifestJson = Get-Content -Raw (Join-Path $cacheRoot 'manifest.json')
        $manifestJson | Should -Match '"generatedUtc"\s*:\s*"2026-07-20T00:00:00Z"'
        $manifest = $manifestJson | ConvertFrom-Json
        $manifest.discoveryMode | Should -Be 'cached_manifest_explicit'
    }

    It 'rejects a cached manifest that omits the required generated timestamp' {
        $cacheRoot = Join-Path $script:TempCacheRoot 'cache'
        $pagesRoot = Join-Path $cacheRoot 'pages'
        New-Item -ItemType Directory -Path $pagesRoot -Force | Out-Null

        $pageFileName = 'sample-page.md'
        'sample markdown' | Set-Content -Path (Join-Path $pagesRoot $pageFileName) -Encoding UTF8

        @{
            discoveryMode = 'live_sitemap'
            format = 'markdown'
            source = @{ sitemapUrl = 'https://docs.aveva.com/sitemap.xml'; scope = 'bundle/xr/page-html' }
            counters = @{ cacheTotal = 1; cacheUpdated = 0; cacheReused = 1; cacheFailed = 0 }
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
        } | ConvertTo-Json -Depth 5 | Set-Content -Path (Join-Path $cacheRoot 'manifest.json') -Encoding UTF8

        $output = & pwsh -NoProfile -File $script:ScriptPath -CacheRoot $script:TempCacheRoot -UseCachedManifest *>&1

        $LASTEXITCODE | Should -Be 1
        ($output -join "`n") | Should -Match 'STATUS=hard_failure'
    }

    It 'rejects a cached manifest from a different documentation bundle' {
        foreach ($functionName in @('Get-Prop', 'Test-PropExists', 'TryGet-NonNegativeIntProp', 'Test-Iso8601UtcTimestamp', 'Test-XrDocumentationPageUrl', 'Read-CompatibleManifest', 'LoadManifest')) {
            $functionAst = $script:ScriptAst.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $functionName }, $true)
            . ([scriptblock]::Create($functionAst.Extent.Text))
        }

        $cacheRoot = Join-Path $script:TempCacheRoot 'cache'
        $pagesRoot = Join-Path $cacheRoot 'pages'
        New-Item -ItemType Directory -Path $pagesRoot -Force | Out-Null
        $script:manifestPath = Join-Path $cacheRoot 'manifest.json'
        $script:SitemapUrl = 'https://docs.aveva.com/sitemap.xml'
        $script:SourceScope = 'bundle/xr/page-html'

        @{
            generatedUtc = '2026-07-20T00:00:00Z'
            discoveryMode = 'live_sitemap'
            format = 'markdown'
            source = @{ sitemapUrl = 'https://docs.aveva.com/sitemap.xml'; scope = 'bundle/xr-help-test/page-html' }
            counters = @{ cacheTotal = 1; cacheUpdated = 0; cacheReused = 1; cacheFailed = 0 }
            pages = @(@{
                url = 'https://docs.aveva.com/bundle/xr-help-test/page/1.html'
                title = 'Old Bundle Page'
                lastmod = '2026-07-20T00:00:00Z'
                markdownPath = 'pages/old-bundle-page.md'
                markdownSha256 = 'abc123'
                hasRelevantImages = $false
                relevantImageCount = 0
                status = 'ok'
                updatedUtc = '2026-07-20T00:00:00Z'
            })
        } | ConvertTo-Json -Depth 5 | Set-Content -Path $script:manifestPath -Encoding UTF8

        (LoadManifest).Count | Should -Be 0
    }

    It 'rejects a cached manifest when counters do not match the page entries' {
        foreach ($functionName in @('Get-Prop', 'Test-PropExists', 'TryGet-NonNegativeIntProp', 'Test-Iso8601UtcTimestamp', 'Test-XrDocumentationPageUrl', 'Read-CompatibleManifest', 'LoadManifest', 'Get-ManifestGeneratedUtc')) {
            $functionAst = $script:ScriptAst.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $functionName }, $true)
            . ([scriptblock]::Create($functionAst.Extent.Text))
        }

        $cacheRoot = Join-Path $script:TempCacheRoot 'cache'
        $pagesRoot = Join-Path $cacheRoot 'pages'
        New-Item -ItemType Directory -Path $pagesRoot -Force | Out-Null
        $script:manifestPath = Join-Path $cacheRoot 'manifest.json'
        $script:SitemapUrl = 'https://docs.aveva.com/sitemap.xml'
        $script:SourceScope = 'bundle/xr/page-html'

        @{
            generatedUtc = '2026-07-20T00:00:00Z'
            discoveryMode = 'live_sitemap'
            format = 'markdown'
            source = @{ sitemapUrl = 'https://docs.aveva.com/sitemap.xml'; scope = 'bundle/xr/page-html' }
            counters = @{ cacheTotal = 2; cacheUpdated = 0; cacheReused = 1; cacheFailed = 0 }
            pages = @(@{
                url = 'https://docs.aveva.com/bundle/xr/page/1.html'
                title = 'Sample Page'
                lastmod = '2026-07-20T00:00:00Z'
                markdownPath = 'pages/sample-page.md'
                markdownSha256 = 'abc123'
                hasRelevantImages = $false
                relevantImageCount = 0
                status = 'ok'
                updatedUtc = '2026-07-20T00:00:00Z'
            })
        } | ConvertTo-Json -Depth 5 | Set-Content -Path $script:manifestPath -Encoding UTF8

        (LoadManifest).Count | Should -Be 0
        (Get-ManifestGeneratedUtc) | Should -Be ''
    }

    It 'rejects cached manifests with malformed timestamps, duplicate URLs, or non-XR page URLs' {
        foreach ($functionName in @('Get-Prop', 'Test-PropExists', 'TryGet-NonNegativeIntProp', 'Test-Iso8601UtcTimestamp', 'Test-XrDocumentationPageUrl', 'Read-CompatibleManifest')) {
            $functionAst = $script:ScriptAst.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $functionName }, $true)
            . ([scriptblock]::Create($functionAst.Extent.Text))
        }

        $cacheRoot = Join-Path $script:TempCacheRoot 'cache'
        $pagesRoot = Join-Path $cacheRoot 'pages'
        $manifestPath = Join-Path $cacheRoot 'manifest.json'
        New-Item -ItemType Directory -Path $pagesRoot -Force | Out-Null
        $script:SitemapUrl = 'https://docs.aveva.com/sitemap.xml'
        $script:SourceScope = 'bundle/xr/page-html'

        $invalidCases = @(
            @{
                Name = 'malformed timestamp'
                Manifest = @{
                    generatedUtc = ''
                    discoveryMode = 'live_sitemap'
                    format = 'markdown'
                    source = @{ sitemapUrl = 'https://docs.aveva.com/sitemap.xml'; scope = 'bundle/xr/page-html' }
                    counters = @{ cacheTotal = 1; cacheUpdated = 0; cacheReused = 1; cacheFailed = 0 }
                    pages = @(@{
                        url = 'https://docs.aveva.com/bundle/xr/page/1.html'
                        title = 'Sample Page'
                        lastmod = '2026-07-20T00:00:00Z'
                        markdownPath = 'pages/sample-page.md'
                        markdownSha256 = 'abc123'
                        hasRelevantImages = $false
                        relevantImageCount = 0
                        status = 'ok'
                        updatedUtc = '2026-07-20T00:00:00Z'
                    })
                }
            },
            @{
                Name = 'duplicate URLs'
                Manifest = @{
                    generatedUtc = '2026-07-20T00:00:00Z'
                    discoveryMode = 'live_sitemap'
                    format = 'markdown'
                    source = @{ sitemapUrl = 'https://docs.aveva.com/sitemap.xml'; scope = 'bundle/xr/page-html' }
                    counters = @{ cacheTotal = 2; cacheUpdated = 0; cacheReused = 2; cacheFailed = 0 }
                    pages = @(
                        @{
                            url = 'https://docs.aveva.com/bundle/xr/page/1.html'
                            title = 'Sample Page'
                            lastmod = '2026-07-20T00:00:00Z'
                            markdownPath = 'pages/sample-page.md'
                            markdownSha256 = 'abc123'
                            hasRelevantImages = $false
                            relevantImageCount = 0
                            status = 'ok'
                            updatedUtc = '2026-07-20T00:00:00Z'
                        },
                        @{
                            url = 'https://docs.aveva.com/bundle/xr/page/1.html'
                            title = 'Duplicate Page'
                            lastmod = '2026-07-20T00:00:00Z'
                            markdownPath = 'pages/sample-page-2.md'
                            markdownSha256 = 'def456'
                            hasRelevantImages = $false
                            relevantImageCount = 0
                            status = 'ok'
                            updatedUtc = '2026-07-20T00:00:00Z'
                        }
                    )
                }
            },
            @{
                Name = 'non XR page URL'
                Manifest = @{
                    generatedUtc = '2026-07-20T00:00:00Z'
                    discoveryMode = 'live_sitemap'
                    format = 'markdown'
                    source = @{ sitemapUrl = 'https://docs.aveva.com/sitemap.xml'; scope = 'bundle/xr/page-html' }
                    counters = @{ cacheTotal = 1; cacheUpdated = 0; cacheReused = 1; cacheFailed = 0 }
                    pages = @(@{
                        url = 'https://example.com/page/1.html'
                        title = 'Sample Page'
                        lastmod = '2026-07-20T00:00:00Z'
                        markdownPath = 'pages/sample-page.md'
                        markdownSha256 = 'abc123'
                        hasRelevantImages = $false
                        relevantImageCount = 0
                        status = 'ok'
                        updatedUtc = '2026-07-20T00:00:00Z'
                    })
                }
            }
        )

        foreach ($invalidCase in $invalidCases) {
            $invalidCase.Manifest | ConvertTo-Json -Depth 5 | Set-Content -Path $manifestPath -Encoding UTF8
            (Read-CompatibleManifest -ManifestPath $manifestPath) | Should -BeNullOrEmpty -Because $invalidCase.Name
        }
    }

    It 'rejects the cache pages directory itself as a reusable markdown path' {
        $cacheRoot = Join-Path $script:TempCacheRoot 'cache'
        $pagesRoot = Join-Path $cacheRoot 'pages'
        New-Item -ItemType Directory -Path $pagesRoot -Force | Out-Null
        $script:cacheRoot = $cacheRoot
        $script:pagesRoot = $pagesRoot

        (Resolve-TextPath 'pages') | Should -Be ''
        (Resolve-TextPath $pagesRoot) | Should -Be ''
    }

    It 'resolves a markdown path under pages root regardless of drive-letter or path casing on Windows' -Skip:(-not $IsWindows) {
        $cacheRoot = Join-Path $script:TempCacheRoot 'cache'
        $pagesRoot = Join-Path $cacheRoot 'pages'
        New-Item -ItemType Directory -Path $pagesRoot -Force | Out-Null
        $script:cacheRoot = $cacheRoot
        $script:pagesRoot = $pagesRoot.ToLowerInvariant()

        (Resolve-TextPath 'pages/sample.md') | Should -Not -BeNullOrEmpty
    }

    It 'builds a Markdown cache from the XR sitemap and backend content endpoint in process' {
        $fetchContent = {
            param($Uri, $TimeoutSec)

            if ($Uri -eq 'https://docs.aveva.com/sitemap.xml') {
                return '<sitemapindex><sitemap><loc>https://docs.aveva.com/sitemappart/1.xml</loc></sitemap></sitemapindex>'
            }
            if ($Uri -eq 'https://docs.aveva.com/sitemappart/1.xml') {
                return '<urlset><url><loc>https://docs.aveva.com/bundle/xr/page/1.html</loc><lastmod>2026-07-28</lastmod></url></urlset>'
            }
            if ($Uri -eq 'https://docs-be.aveva.com/bundle/xr/page/1.html') {
                return @'
<html>
<title>XR Sample</title>
<main>
<h1>XR Sample</h1>
<p>Use <strong>XR</strong> with <a href="/guide">the guide</a>.</p>
<ul><li>First</li><li>Second</li></ul>
<pre><code class="language-js">return value;</code></pre>
<img src="/images/scene.png" alt="Scene">
</main>
</html>
'@
            }
            throw "Unexpected URL: $Uri"
        }

        $exitCode = Invoke-DocsCacheBootstrap -FetchContent $fetchContent

        $exitCode | Should -Be 0
        $manifestPath = Join-Path $script:TempCacheRoot 'cache' 'manifest.json'
        $manifest = Get-Content -Raw -LiteralPath $manifestPath | ConvertFrom-Json
        $manifest.source.sitemapUrl | Should -Be 'https://docs.aveva.com/sitemap.xml'
        $manifest.source.scope | Should -Be 'bundle/xr/page-html'
        $manifest.counters.cacheTotal | Should -Be 1
        $manifest.counters.cacheUpdated | Should -Be 1
        $manifest.counters.cacheFailed | Should -Be 0

        $page = $manifest.pages | Select-Object -First 1
        $markdownPath = Join-Path (Join-Path $script:TempCacheRoot 'cache') $page.markdownPath
        $markdown = Get-Content -Raw -LiteralPath $markdownPath
        $page.url | Should -Be 'https://docs.aveva.com/bundle/xr/page/1.html'
        $markdown | Should -Match '# XR Sample'
        $markdown | Should -Match '\*\*XR\*\*'
        $markdown | Should -Match '```js'
        $markdown | Should -Match '!\[Scene\]\(/images/scene\.png\)'
    }

    It 'reuses a cached artifact when both sitemap lastmod values are empty' {
        $initialFetchContent = {
            param($Uri, $TimeoutSec)

            if ($Uri -eq 'https://docs.aveva.com/sitemap.xml') {
                return '<sitemapindex><sitemap><loc>https://docs.aveva.com/sitemappart/1.xml</loc></sitemap></sitemapindex>'
            }
            if ($Uri -eq 'https://docs.aveva.com/sitemappart/1.xml') {
                return '<urlset><url><loc>https://docs.aveva.com/bundle/xr/page/1.html</loc></url></urlset>'
            }
            if ($Uri -eq 'https://docs-be.aveva.com/bundle/xr/page/1.html') {
                return '<html><title>Stable Page</title><main><p>Cached content</p></main></html>'
            }

            throw "Unexpected URL: $Uri"
        }
        $reuseFetchContent = {
            param($Uri, $TimeoutSec)

            if ($Uri -eq 'https://docs.aveva.com/sitemap.xml') {
                return '<sitemapindex><sitemap><loc>https://docs.aveva.com/sitemappart/1.xml</loc></sitemap></sitemapindex>'
            }
            if ($Uri -eq 'https://docs.aveva.com/sitemappart/1.xml') {
                return '<urlset><url><loc>https://docs.aveva.com/bundle/xr/page/1.html</loc></url></urlset>'
            }

            throw "Page fetch should not occur for matching empty lastmod: $Uri"
        }

        (Invoke-DocsCacheBootstrap -FetchContent $initialFetchContent) | Should -Be 0
        (Invoke-DocsCacheBootstrap -FetchContent $reuseFetchContent) | Should -Be 0

        $manifestPath = Join-Path $script:TempCacheRoot 'cache' 'manifest.json'
        $manifest = Get-Content -Raw -LiteralPath $manifestPath | ConvertFrom-Json
        $manifest.counters.cacheUpdated | Should -Be 0
        $manifest.counters.cacheReused | Should -Be 1
        $manifest.counters.cacheFailed | Should -Be 0
    }

    It 'reuses a cached artifact when the sitemap lastmod is an unchanged Z-suffixed UTC timestamp' {
        $initialFetchContent = {
            param($Uri, $TimeoutSec)

            if ($Uri -eq 'https://docs.aveva.com/sitemap.xml') {
                return '<sitemapindex><sitemap><loc>https://docs.aveva.com/sitemappart/1.xml</loc></sitemap></sitemapindex>'
            }
            if ($Uri -eq 'https://docs.aveva.com/sitemappart/1.xml') {
                return '<urlset><url><loc>https://docs.aveva.com/bundle/xr/page/1.html</loc><lastmod>2026-07-20T10:00:00Z</lastmod></url></urlset>'
            }
            if ($Uri -eq 'https://docs-be.aveva.com/bundle/xr/page/1.html') {
                return '<html><title>Stable Page</title><main><p>Cached content</p></main></html>'
            }

            throw "Unexpected URL: $Uri"
        }
        $reuseFetchContent = {
            param($Uri, $TimeoutSec)

            if ($Uri -eq 'https://docs.aveva.com/sitemap.xml') {
                return '<sitemapindex><sitemap><loc>https://docs.aveva.com/sitemappart/1.xml</loc></sitemap></sitemapindex>'
            }
            if ($Uri -eq 'https://docs.aveva.com/sitemappart/1.xml') {
                return '<urlset><url><loc>https://docs.aveva.com/bundle/xr/page/1.html</loc><lastmod>2026-07-20T10:00:00Z</lastmod></url></urlset>'
            }

            throw "Page fetch should not occur for a matching Z-suffixed lastmod: $Uri"
        }

        (Invoke-DocsCacheBootstrap -FetchContent $initialFetchContent) | Should -Be 0
        (Invoke-DocsCacheBootstrap -FetchContent $reuseFetchContent) | Should -Be 0

        $manifestPath = Join-Path $script:TempCacheRoot 'cache' 'manifest.json'
        $manifest = Get-Content -Raw -LiteralPath $manifestPath | ConvertFrom-Json
        $manifest.counters.cacheUpdated | Should -Be 0
        $manifest.counters.cacheReused | Should -Be 1
        $manifest.counters.cacheFailed | Should -Be 0
    }

    It 'retains a prior Markdown artifact when a refreshed page fetch fails' {
        $initialFetchContent = {
            param($Uri, $TimeoutSec)

            if ($Uri -eq 'https://docs.aveva.com/sitemap.xml') {
                return '<sitemapindex><sitemap><loc>https://docs.aveva.com/sitemappart/1.xml</loc></sitemap></sitemapindex>'
            }
            if ($Uri -eq 'https://docs.aveva.com/sitemappart/1.xml') {
                return '<urlset><url><loc>https://docs.aveva.com/bundle/xr/page/1.html</loc><lastmod>2026-07-20</lastmod></url></urlset>'
            }
            if ($Uri -eq 'https://docs-be.aveva.com/bundle/xr/page/1.html') {
                return '<html><title>Stable Page</title><main><p>Last known good content</p></main></html>'
            }
            throw "Unexpected URL: $Uri"
        }
        $failedRefreshFetchContent = {
            param($Uri, $TimeoutSec)

            if ($Uri -eq 'https://docs.aveva.com/sitemap.xml') {
                return '<sitemapindex><sitemap><loc>https://docs.aveva.com/sitemappart/1.xml</loc></sitemap></sitemapindex>'
            }
            if ($Uri -eq 'https://docs.aveva.com/sitemappart/1.xml') {
                return '<urlset><url><loc>https://docs.aveva.com/bundle/xr/page/1.html</loc><lastmod>2026-07-21</lastmod></url></urlset>'
            }
            if ($Uri -eq 'https://docs-be.aveva.com/bundle/xr/page/1.html') {
                throw 'Page request failed'
            }
            throw "Unexpected URL: $Uri"
        }

        (Invoke-DocsCacheBootstrap -FetchContent $initialFetchContent) | Should -Be 0
        $initialManifestPath = Join-Path $script:TempCacheRoot 'cache' 'manifest.json'
        $initialManifest = Get-Content -Raw -LiteralPath $initialManifestPath | ConvertFrom-Json
        $initialPage = $initialManifest.pages | Select-Object -First 1
        $initialMarkdownPath = Join-Path (Join-Path $script:TempCacheRoot 'cache') $initialPage.markdownPath

        (Invoke-DocsCacheBootstrap -FetchContent $failedRefreshFetchContent) | Should -Be 3

        $refreshedManifest = Get-Content -Raw -LiteralPath $initialManifestPath | ConvertFrom-Json
        $refreshedPage = $refreshedManifest.pages | Select-Object -First 1
        $refreshedManifest.generatedUtc | Should -Be $initialManifest.generatedUtc
        $refreshedPage.status | Should -Be 'failed'
        $refreshedPage.markdownPath | Should -Be $initialPage.markdownPath
        $refreshedPage.markdownSha256 | Should -Be $initialPage.markdownSha256
        (Test-Path -LiteralPath $initialMarkdownPath) | Should -BeTrue
        (Get-Content -Raw -LiteralPath $initialMarkdownPath) | Should -Match 'Last known good content'
    }

    It 'verifies a complete XR cache against the live sitemap fixture' {
        $fetchContent = {
            param($Uri, $TimeoutSec)

            if ($Uri -eq 'https://docs.aveva.com/sitemap.xml') {
                return '<sitemapindex><sitemap><loc>https://docs.aveva.com/sitemappart/1.xml</loc></sitemap></sitemapindex>'
            }
            if ($Uri -eq 'https://docs.aveva.com/sitemappart/1.xml') {
                return '<urlset><url><loc>https://docs.aveva.com/bundle/xr/page/1.html</loc><lastmod>2026-07-28</lastmod></url></urlset>'
            }
            if ($Uri -eq 'https://docs-be.aveva.com/bundle/xr/page/1.html') {
                return '<html><title>XR Sample</title><main><p>Cached content</p></main></html>'
            }
            throw "Unexpected URL: $Uri"
        }

        (Invoke-DocsCacheBootstrap -FetchContent $fetchContent) | Should -Be 0
        $script:VerifyOnly = $true
        try {
            (Invoke-DocsCacheBootstrap -FetchContent $fetchContent) | Should -Be 0
        }
        finally {
            $script:VerifyOnly = $false
        }
    }

    It 'treats an absolute manifest markdown path outside cache pages as missing during verify-only' {
        $externalRoot = Join-Path ([System.IO.Path]::GetTempPath()) ([System.Guid]::NewGuid().ToString())
        $externalMarkdownPath = Join-Path $externalRoot 'outside-cache.md'
        $cacheRoot = Join-Path $script:TempCacheRoot 'cache'
        $pagesRoot = Join-Path $cacheRoot 'pages'
        New-Item -ItemType Directory -Path $pagesRoot, $externalRoot -Force | Out-Null
        'outside cache' | Set-Content -LiteralPath $externalMarkdownPath -Encoding UTF8

        @{
            generatedUtc = '2026-07-20T00:00:00Z'
            discoveryMode = 'live_sitemap'
            format = 'markdown'
            source = @{ sitemapUrl = 'https://docs.aveva.com/sitemap.xml'; scope = 'bundle/xr/page-html' }
            counters = @{ cacheTotal = 1; cacheUpdated = 0; cacheReused = 1; cacheFailed = 0 }
            pages = @(@{
                url = 'https://docs.aveva.com/bundle/xr/page/1.html'
                title = 'Sample Page'
                lastmod = '2026-07-20T00:00:00Z'
                markdownPath = $externalMarkdownPath
                markdownSha256 = 'abc123'
                hasRelevantImages = $false
                relevantImageCount = 0
                status = 'ok'
                updatedUtc = '2026-07-20T00:00:00Z'
            })
        } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $cacheRoot 'manifest.json') -Encoding UTF8

        $fetchContent = {
            param($Uri, $TimeoutSec)

            if ($Uri -eq 'https://docs.aveva.com/sitemap.xml') {
                return '<sitemapindex><sitemap><loc>https://docs.aveva.com/sitemappart/1.xml</loc></sitemap></sitemapindex>'
            }
            if ($Uri -eq 'https://docs.aveva.com/sitemappart/1.xml') {
                return '<urlset><url><loc>https://docs.aveva.com/bundle/xr/page/1.html</loc><lastmod>2026-07-20T00:00:00Z</lastmod></url></urlset>'
            }
            throw "Unexpected URL: $Uri"
        }

        $script:VerifyOnly = $true
        try {
            (Invoke-DocsCacheBootstrap -FetchContent $fetchContent) | Should -Be 4
        }
        finally {
            $script:VerifyOnly = $false
            Remove-Item -LiteralPath $externalRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'rebuilds a page instead of reusing an absolute manifest markdown path outside cache pages' {
        $externalRoot = Join-Path ([System.IO.Path]::GetTempPath()) ([System.Guid]::NewGuid().ToString())
        $externalMarkdownPath = Join-Path $externalRoot 'outside-cache.md'
        $cacheRoot = Join-Path $script:TempCacheRoot 'cache'
        $pagesRoot = Join-Path $cacheRoot 'pages'
        New-Item -ItemType Directory -Path $pagesRoot, $externalRoot -Force | Out-Null
        'outside cache' | Set-Content -LiteralPath $externalMarkdownPath -Encoding UTF8

        @{
            generatedUtc = '2026-07-20T00:00:00Z'
            discoveryMode = 'live_sitemap'
            format = 'markdown'
            source = @{ sitemapUrl = 'https://docs.aveva.com/sitemap.xml'; scope = 'bundle/xr/page-html' }
            counters = @{ cacheTotal = 1; cacheUpdated = 0; cacheReused = 1; cacheFailed = 0 }
            pages = @(@{
                url = 'https://docs.aveva.com/bundle/xr/page/1.html'
                title = 'Sample Page'
                lastmod = '2026-07-20T00:00:00Z'
                markdownPath = $externalMarkdownPath
                markdownSha256 = 'abc123'
                hasRelevantImages = $false
                relevantImageCount = 0
                status = 'ok'
                updatedUtc = '2026-07-20T00:00:00Z'
            })
        } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $cacheRoot 'manifest.json') -Encoding UTF8

        $fetchContent = {
            param($Uri, $TimeoutSec)

            if ($Uri -eq 'https://docs.aveva.com/sitemap.xml') {
                return '<sitemapindex><sitemap><loc>https://docs.aveva.com/sitemappart/1.xml</loc></sitemap></sitemapindex>'
            }
            if ($Uri -eq 'https://docs.aveva.com/sitemappart/1.xml') {
                return '<urlset><url><loc>https://docs.aveva.com/bundle/xr/page/1.html</loc><lastmod>2026-07-20T00:00:00Z</lastmod></url></urlset>'
            }
            if ($Uri -eq 'https://docs-be.aveva.com/bundle/xr/page/1.html') {
                return '<html><title>Sample Page</title><main><p>Rebuilt content</p></main></html>'
            }
            throw "Unexpected URL: $Uri"
        }

        try {
            (Invoke-DocsCacheBootstrap -FetchContent $fetchContent) | Should -Be 0

            $manifest = Get-Content -Raw -LiteralPath (Join-Path $cacheRoot 'manifest.json') | ConvertFrom-Json
            $manifest.counters.cacheUpdated | Should -Be 1
            $manifest.counters.cacheReused | Should -Be 0
            $manifest.pages[0].markdownPath | Should -Match '^pages/'
            (Test-Path -LiteralPath (Join-Path $cacheRoot $manifest.pages[0].markdownPath)) | Should -BeTrue
        }
        finally {
            Remove-Item -LiteralPath $externalRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'returns locked when another process holds the shared update lock' {
        $lockPath = Join-Path $script:TempCacheRoot '.cache-update.lock'
        New-Item -ItemType Directory -Path $script:TempCacheRoot -Force | Out-Null
        $lockStream = [System.IO.File]::Open($lockPath, [System.IO.FileMode]::OpenOrCreate, [System.IO.FileAccess]::ReadWrite, [System.IO.FileShare]::None)

        try {
            $output = & pwsh -NoProfile -File $script:ScriptPath -CacheRoot $script:TempCacheRoot -LockTimeoutSec 0 *>&1

            $LASTEXITCODE | Should -Be 6
            ($output -join "`n") | Should -Match 'STATUS=locked'
        }
        finally {
            $lockStream.Dispose()
        }
    }

    It 'returns locked in verify-only mode when another process holds the shared update lock' {
        $lockPath = Join-Path $script:TempCacheRoot '.cache-update.lock'
        New-Item -ItemType Directory -Path $script:TempCacheRoot -Force | Out-Null
        $lockStream = [System.IO.File]::Open($lockPath, [System.IO.FileMode]::OpenOrCreate, [System.IO.FileAccess]::ReadWrite, [System.IO.FileShare]::None)

        try {
            $output = & pwsh -NoProfile -File $script:ScriptPath -CacheRoot $script:TempCacheRoot -VerifyOnly -LockTimeoutSec 0 *>&1

            $LASTEXITCODE | Should -Be 6
            ($output -join "`n") | Should -Match 'STATUS=locked'
        }
        finally {
            $lockStream.Dispose()
        }
    }
}
