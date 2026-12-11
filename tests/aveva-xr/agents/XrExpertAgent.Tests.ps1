#!/usr/bin/env pwsh
# Copyright (c) AVEVA.
# SPDX-License-Identifier: MIT
#Requires -Modules Pester
Describe 'XR Expert Agent' -Tag 'Unit' {
    BeforeAll {
        $script:RepoRoot = Join-Path $PSScriptRoot '..' '..' '..'
        $script:AgentPath = Join-Path $script:RepoRoot 'plugins' 'aveva-xr' 'agents' 'xr-expert.agent.md'
        $script:SkillPath = Join-Path $script:RepoRoot 'plugins' 'aveva-xr' 'skills' 'xr-knowledge' 'SKILL.md'
        $script:StaticValidatorPath = Join-Path $script:RepoRoot 'plugins' 'aveva-xr' 'skills' 'xr-project-validation' 'scripts' 'Validate-XrProject.ps1'
        $script:WorkflowReferencePath = Join-Path $script:RepoRoot 'plugins' 'aveva-xr' 'skills' 'xr-knowledge' 'references' 'xr_workflow.md'
        $script:AgentContent = Get-Content -Raw -LiteralPath $script:AgentPath
        $script:SkillContent = Get-Content -Raw -LiteralPath $script:SkillPath
        $script:WorkflowReferenceContent = Get-Content -Raw -LiteralPath $script:WorkflowReferencePath
        $script:PwshExecutablePath = (Get-Command -Name 'pwsh' -ErrorAction Stop | Select-Object -First 1).Source
    }

    It 'is published as a user-invocable marketplace agent' {
        $script:AgentContent | Should -Match '(?m)^name:\s*"AVEVA''s XR Expert Agent"\r?$'
        $script:AgentContent | Should -Match '(?m)^maintainer:\s*niccolo\.mangiarotti@aveva\.com\r?$'
        $script:AgentContent | Should -Match '(?m)^argument-hint:\s*Describe the XR project, feature, issue, or XRS/XML change you need\.\r?$'
        $script:AgentContent | Should -Match '(?m)^user-invocable:\s*true\r?$'
        $script:AgentContent | Should -Not -Match '(?m)^tools:'
    }

    It 'uses the published xr-knowledge skill as its canonical domain source' {
        $script:SkillPath | Should -Exist
        $script:AgentContent | Should -Match 'consumes the `xr-knowledge` skill as its canonical XR domain source\.'
        $script:AgentContent | Should -Match 'follow its Required Workflow\.'
        $script:AgentContent | Should -Match 'Read `references/xr_bundles\.md` first'
        $script:AgentContent | Should -Match '\[Validate-XrProject\.ps1\]\(\.\./skills/xr-project-validation/scripts/Validate-XrProject\.ps1\)'
    }

    It 'delegates the canonical reference inventory to the xr-knowledge skill' {
        foreach ($reference in @(
            'references/xml_grammar.md',
            'references/xr_bundles.md',
            'references/xr_workflow.md',
            'references/xrs_info.md',
            'references/xrs_runtime_api.md',
            'references/xrs_grammar.md',
            'references/xr_project.md',
            'references/xml_scene.md'
        )) {
            $script:SkillContent.Contains($reference) | Should -BeTrue
        }
    }

    It 'defers knowledge loading until actionable work and verifies bundled resources' {
        $script:AgentContent | Should -Match '## Activation Gate'
        $script:AgentContent | Should -Match 'Do not resolve the skill, verify resources, or load references for greetings'
        $script:AgentContent | Should -Match 'complete the Mandatory Request Processing Order before providing XR-specific guidance, generating code, or changing XR project files\.'

        $script:AgentContent.Contains('each reference selected by its routing table, resolved as `references/<file>` beside the skill') | Should -BeTrue
    }

    It 'uses the XR Documentation Caching SKILL optionally with seven-day preferences' {
        $script:AgentContent | Should -Match 'optional `xr-documentation-caching` skill and its `Bootstrap-XrDocumentationCache\.ps1` and `Get-XrDocumentationCacheState\.ps1` scripts\.'
        $script:AgentContent.Contains('Local Cache State Inspection Procedure') | Should -BeTrue
        $script:AgentContent.Contains('`SHARED_CACHE_ROOT` is `<user-home>/.aveva-xr/xr-documentation-cache`') | Should -BeTrue
        $script:AgentContent.Contains('`RUNTIME_ROOT` is `<user-home>/.aveva-xr/xr-expert-runtime`.') | Should -BeTrue
        $script:AgentContent.Contains('`CACHE_PREFERENCE_PATH` is the platform-native path obtained by joining `RUNTIME_ROOT` with `cache-preference.json`; do not hard-code a backslash separator.') | Should -BeTrue
        $script:AgentContent.Contains('`CACHE_PROMPT_INTERVAL_DAYS` is `7`.') | Should -BeTrue
        $script:AgentContent.Contains('The two decision timestamps are independent.') | Should -BeTrue
        $script:AgentContent.Contains('Cached XR Documentation is not available. I can download and cache it locally to make future XR Documentation access faster and more consistent.') | Should -BeTrue
        $script:AgentContent.Contains('If you skip it, I will continue this work using official online AVEVA XR Documentation as needed.') | Should -BeTrue
        $script:AgentContent.Contains('Local cached XR Documentation is available and will be used for this work. Would you like me to check for updates and refresh it?') | Should -BeTrue
        $script:AgentContent.Contains('Do not run `-VerifyOnly` automatically for XR Expert.') | Should -BeTrue
        $script:AgentContent.Contains('If state is `locked`, report that another XR Agent is building or updating the cache.') | Should -BeTrue
        $script:AgentContent.Contains('If the XR Documentation Caching SKILL or its required scripts are unavailable, do not silently continue.') | Should -BeTrue
        $script:AgentContent.Contains('The XR Documentation Caching SKILL is unavailable. I can continue using official online AVEVA XR Documentation, but I cannot use or create a local XR Documentation cache for this work.') | Should -BeTrue
        $script:AgentContent.Contains('Please verify that your `aveva-xr` plugin includes the `xr-documentation-caching` skill and its required scripts.') | Should -BeTrue
        $script:AgentContent.Contains('Do you want to continue without local caching?') | Should -BeTrue
        $script:AgentContent.Contains('If the user confirms, continue the current request using official online AVEVA XR Documentation without local cache inspection, caching prompts, cache build/update, or cache preference processing.') | Should -BeTrue
        $script:AgentContent.Contains('Cache build or update is never required to continue the requested XR task.') | Should -BeTrue
        $script:AgentContent.Contains("apply the XR Documentation Caching SKILL's Cache Build/Update Execution Contract") | Should -BeTrue
        $script:AgentContent.Contains('terminal result is `STATUS=success` and the re-checked state is `healthy`') | Should -BeTrue
    }

    It 'preserves abstract seven-day preference semantics without an agent-specific script' {
        $script:AgentContent.Contains('### Preference State Procedure') | Should -BeTrue
        $script:AgentContent.Contains('If the preference file does not exist or cannot be read or parsed, treat all decision values and timestamps as missing.') | Should -BeTrue
        $script:AgentContent.Contains('It is false only when `missingCacheDecision` is `skip` and `missingCacheDecisionUtc` is less than seven days old.') | Should -BeTrue
        $script:AgentContent.Contains('It is true for a missing or malformed preference, an expired skip, or any `missingCacheDecision` other than `skip`, including `download`.') | Should -BeTrue
        $script:AgentContent.Contains('It is true when `updateCheckDecisionUtc` is missing, malformed, or at least seven days old.') | Should -BeTrue
        $script:AgentContent.Contains('atomically replace `CACHE_PREFERENCE_PATH` with JSON containing the four permitted fields.') | Should -BeTrue
        $script:AgentContent.Contains('When a missing-cache download completes with `STATUS=success` and the re-checked local state is `healthy`, also set `updateCheckDecision=update`') | Should -BeTrue
        $script:AgentContent.Contains('The just-completed live-sitemap download satisfies the update check and must not trigger an immediate update prompt on the next request.') | Should -BeTrue
        $script:AgentContent | Should -Not -Match 'Manage-XrExpertCachePreference\.ps1'
    }

    It 'resolves cache decisions before task-specific work and keeps preflight quiet' {
        $script:AgentContent | Should -Match '## Mandatory Request Processing Order'
        $script:AgentContent.Contains('Only after the cache decision is resolved, load the task-specific XR references and documentation needed to process the request.') | Should -BeTrue
        $script:AgentContent.Contains('If a cache prompt is due, show the exact applicable prompt and stop. When the Resource Loading Started message was displayed, it is the only permitted preceding output.') | Should -BeTrue
        $script:AgentContent.Contains('Never infer a cache choice from prior conversation, agent memory, or cache history.') | Should -BeTrue
        $script:AgentContent.Contains('### Resource Loading Narrative') | Should -BeTrue
        $script:AgentContent.Contains('I am loading the XR knowledge, documentation resources, and local cache state needed for this request. This may take a while.') | Should -BeTrue
        $script:AgentContent.Contains('XR resources are ready. I will now process your request.') | Should -BeTrue
        $script:AgentContent.Contains('Track XR resource loading across the current conversation:') | Should -BeTrue
        $script:AgentContent.Contains('When an actionable request needs an XR Knowledge, related skill, or documentation resource that is not yet loaded in the current conversation, display this exact message once before loading it:') | Should -BeTrue
        $script:AgentContent.Contains('This normally occurs for the first actionable XR request.') | Should -BeTrue
        $script:AgentContent.Contains('Do not display this message for subsequent requests that only reuse already loaded resources.') | Should -BeTrue
        $script:AgentContent.Contains('If a later request needs an additional XR Knowledge, related skill, or documentation resource that has not yet been loaded, display the message for that new resource load.') | Should -BeTrue
        $script:AgentContent.Contains('If a cache prompt pauses a new resource load, preserve this lifecycle state while waiting for the user''s answer.') | Should -BeTrue
        $script:AgentContent | Should -Not -Match '10-second|10 seconds|Delayed Resource Loading Narrative'
        $script:AgentContent.Contains('## Quiet Preflight and User Messaging') | Should -BeTrue
        $script:AgentContent.Contains('except for the Resource Loading Narrative when a new resource load is required and cache build/update progress') | Should -BeTrue
        $script:AgentContent.Contains('Do not emit any other interim, planning, or progress message before, during, or after those operations.') | Should -BeTrue
        $script:AgentContent.Contains('Do not announce intended work') | Should -BeTrue
        $script:AgentContent.Contains('Do not report successful resource checks, resolved skill paths, local bundle/reference discoveries, absent preference files, cache classifications, cache locations, fallback path resolution, workspace searches, or online lookup before the requested answer.') | Should -BeTrue
        $script:AgentContent.Contains('The only permitted preceding output is the Resource Loading Started message when a new resource load is required for that request.') | Should -BeTrue
        $script:AgentContent.Contains('When no cache choice is due, continue directly to the requested work and return only the requested answer; do not mention routine preflight, routine cache use, or routine bundled-resource reads.') | Should -BeTrue
        $script:AgentContent.Contains("When a build or update is required, apply the XR Documentation Caching SKILL's Cache Build/Update Execution Contract.") | Should -BeTrue
    }

    It 'uses official AVEVA XR Documentation as an authoritative validation source' {
        $script:AgentContent | Should -Match '## Online AVEVA XR Documentation'
        $script:AgentContent | Should -Match 'https://docs\.aveva\.com/bundle/xr'
        $script:AgentContent | Should -Match 'Validate generated XR code and configuration against the relevant official documentation before presenting it as correct\.'
        $script:AgentContent | Should -Match "Apply the ``xr-knowledge`` skill's Constraints for authoritative-source treatment, non-AVEVA content, and official-vs-local-reference conflicts"
        $script:AgentContent | Should -Match 'official AVEVA XR Documentation pages consulted'
        $script:AgentContent | Should -Not -Match 'Do not download, cache, or retrieve online documentation unless the user explicitly asks'
    }

    It 'routes XML and XRS code work to focused official documentation' {
        $script:AgentContent | Should -Match '### Language-Focused Documentation Retrieval'
        $script:AgentContent | Should -Match '\[XML Scripting Language\]\(https://docs\.aveva\.com/bundle/xr-studio/page/1345888\.html\)'
        $script:AgentContent | Should -Match '\[XRS Scripting Language\]\(https://docs\.aveva\.com/bundle/xr-studio/page/1345889\.html\)'
        $script:AgentContent.Contains('When the local cache is healthy, locate the applicable root page and task-relevant child pages') | Should -BeTrue
        $script:AgentContent.Contains('Do not load every child page in either documentation section by default.') | Should -BeTrue
        $script:AgentContent.Contains('For work that combines XML Scripting and XRS, apply both routes.') | Should -BeTrue
        $script:AgentContent.Contains('they do not replace the `xr-knowledge` baseline, version matching, conflict handling, or inspection of the installed project and Bundle.') | Should -BeTrue
        $script:AgentContent.Contains('Consult other cached or official XR Documentation only when the loaded `xr-knowledge` references, the applicable language route, and already loaded task-specific sources do not provide the necessary detail.') | Should -BeTrue
    }

    It 'retains static validation and user-initiated runtime verification safeguards' {
        $script:AgentContent.Contains('XR projects are self-contained in a single project directory.') | Should -BeTrue
        $script:AgentContent.Contains('The `xr-expert-runtime` directory under `<user-home>/.aveva-xr`; create it when absent, then verify that it is writable.') | Should -BeTrue
        $script:AgentContent.Contains('do not assume a universal `empty_nx` template.') | Should -BeTrue
        $script:AgentContent.Contains('Runtime verification is performed by the user in XR Studio or XRViewer.') | Should -BeTrue
        $script:AgentContent.Contains('### Static Project Validation') | Should -BeTrue
        $script:AgentContent.Contains('Static validation is the default validation stage') | Should -BeTrue
        $validatorContent = Get-Content -Raw -LiteralPath $script:StaticValidatorPath
        $validatorContent | Should -Not -Match 'Start-Process|XRViewer\.exe'
        $script:AgentContent.Contains('Complete all requested project edits before running validation.') | Should -BeTrue
        $script:AgentContent.Contains('Static validation remains the implementation correctness baseline; runtime logs provide supplementary runtime evidence.') | Should -BeTrue
        $script:AgentContent.Contains('### User-Initiated Runtime Verification') | Should -BeTrue
        $script:AgentContent.Contains('You can verify runtime behavior in XR Studio or XRViewer. When you have finished, tell me which context you used and I can inspect the relevant fresh log for follow-up.') | Should -BeTrue
        $script:AgentContent.Contains('Use this statement as a nonblocking completion note.') | Should -BeTrue
        $script:AgentContent.Contains('describe the manual XR Studio or XRViewer workflow and the available post-run log analysis.') | Should -BeTrue
        $script:AgentContent | Should -Not -Match 'XRViewer Resolution for Optional Runtime Smoke Tests|Start-Process|XR_BUNDLE_ROOT|run the runtime smoke test|launch_xrviewer\.bat|start XRViewer\.exe'
        $script:AgentContent.Contains('project.mwprj') | Should -BeTrue
        $script:AgentContent.Contains('project.manifest') | Should -BeTrue
        $script:AgentContent.Contains('framework version requires it') | Should -BeTrue
        $script:AgentContent.Contains('engine.log') | Should -BeTrue
        $script:AgentContent.Contains('project-root `AGENTS.md`') | Should -BeTrue
        $script:AgentContent.Contains('patterns in `xrs_info.md`') | Should -BeTrue
        $script:AgentContent.Contains('API in `xrs_runtime_api.md`') | Should -BeTrue
        $script:AgentContent.Contains('rules and boundaries in `xr_workflow.md`') | Should -BeTrue
        $script:AgentContent.Contains('Use `xrs_grammar.md` to write correct XRS scripts.') | Should -BeTrue
        $script:AgentContent.Contains('When in doubt, ask the user before modifying anything.') | Should -BeTrue
        $script:AgentContent.Contains('Always put all configuration parameters in `config.xml`, including those not used by default.') | Should -BeTrue
        $script:AgentContent.Contains('use the complete `config.xml` from the selected starting template as the reference.') | Should -BeTrue
        $script:AgentContent | Should -Not -Match 'use the complete `config\.xml` in `empty_nx` as the reference\.'
        $script:AgentContent.Contains('Runtime verification is performed by the user in XR Studio or XRViewer; analyze fresh logs when the user asks for follow-up.') | Should -BeTrue
        $script:AgentContent.Contains('Follow the file formats specified in the loaded knowledge references.') | Should -BeTrue
        $script:AgentContent.Contains("Never write or modify files inside the ``xr-project-validation`` skill's ``scripts`` directory.") | Should -BeTrue
        $script:AgentContent | Should -Not -Match 'Do not pass `-CacheRoot`'
    }

    It 'distinguishes XRViewer runtime logs from XR Studio Graphic Context Editor logs' {
        $script:WorkflowReferenceContent.Contains('### 4.4 XR Studio Graphic Context Editor Log') | Should -BeTrue
        $script:WorkflowReferenceContent.Contains('%APPDATA%\AVEVA XR Studio\engineering.log') | Should -BeTrue
        $script:WorkflowReferenceContent.Contains('It is evidence of the editor-hosted run and does not prove standalone XRViewer behavior.') | Should -BeTrue
        $script:AgentContent.Contains('### Runtime and XR Studio Editor Log Analysis') | Should -BeTrue
        $script:AgentContent.Contains('`PROJECT_ROOT\engine.log` is the project-local runtime log for a user-run standalone project instance in XRViewer.') | Should -BeTrue
        $script:AgentContent.Contains('`%APPDATA%\<Application Product Name>\engineering.log` is the XR Studio host log for the current user.') | Should -BeTrue
        $script:AgentContent.Contains('By default, resolve it as `%APPDATA%\AVEVA XR Studio\engineering.log`.') | Should -BeTrue
        $script:AgentContent.Contains('engineering.log` is shared across projects and XR Studio sessions.') | Should -BeTrue
        $script:AgentContent.Contains('Report findings exclusively from the most recent project-correlated session.') | Should -BeTrue
        $script:AgentContent.Contains('require project-correlated editor evidence such as `graphic_scene`, `GCEditor`, or an equivalent Graphic Context entry.') | Should -BeTrue
        $script:AgentContent.Contains('Report `engineering.log` findings separately from `engine.log`') | Should -BeTrue
    }

    It 'validates a well-formed project without starting XRViewer' {
        $projectRoot = Join-Path $TestDrive 'valid-project'
        $logicRoot = Join-Path $projectRoot 'GameData' 'Logic'
        $renderSetupPath = Join-Path $projectRoot 'GameData' 'renderSetup.xml'
        New-Item -ItemType Directory -Path $projectRoot | Out-Null
        Set-Content -LiteralPath (Join-Path $projectRoot 'project.manifest') -Value '<Project><Framework currentVersion="0.0.0.0" /></Project>' -Encoding utf8
        Set-Content -LiteralPath (Join-Path $projectRoot 'project.mwprj') -Value '<project currentRunCfg="desktop"><runcfg name="desktop" engineConfig=".\config.xml" /></project>' -Encoding utf8
        Set-Content -LiteralPath (Join-Path $projectRoot 'config.xml') -Value '<config version="1.0"><struct name="Scene"><item name="logic" value=".\GameData\Logic\main.xml" /></struct><struct name="Graphics"><item name="renderSetupFilePath" value=".\GameData\renderSetup.xml" /></struct></config>' -Encoding utf8
        New-Item -ItemType Directory -Path $logicRoot | Out-Null
        Set-Content -LiteralPath (Join-Path $logicRoot 'main.xml') -Value '<ft />' -Encoding utf8
        Set-Content -LiteralPath $renderSetupPath -Value '<renderSetup />' -Encoding utf8

        $output = & $script:PwshExecutablePath -NoProfile -File $script:StaticValidatorPath -ProjectRoot $projectRoot -AllProjectFiles -SkipXrsCompilation 2>&1

        $LASTEXITCODE | Should -Be 0
        ($output -join "`n") | Should -Match 'STATUS=success'
        ($output -join "`n") | Should -Match 'XML_CHECKED=5'
    }

    It 'resolves a relative ProjectRoot against the current PowerShell location when called in process' {
        $projectRoot = Join-Path $TestDrive 'relative-project-root'
        $logicRoot = Join-Path $projectRoot 'GameData' 'Logic'
        $renderSetupPath = Join-Path $projectRoot 'GameData' 'renderSetup.xml'
        $reportPath = Join-Path $TestDrive 'relative-project-root-report.json'
        New-Item -ItemType Directory -Path $projectRoot | Out-Null
        Set-Content -LiteralPath (Join-Path $projectRoot 'project.manifest') -Value '<Project><Framework currentVersion="0.0.0.0" /></Project>' -Encoding utf8
        Set-Content -LiteralPath (Join-Path $projectRoot 'project.mwprj') -Value '<project currentRunCfg="desktop"><runcfg name="desktop" engineConfig=".\config.xml" /></project>' -Encoding utf8
        Set-Content -LiteralPath (Join-Path $projectRoot 'config.xml') -Value '<config version="1.0"><struct name="Scene"><item name="logic" value=".\GameData\Logic\main.xml" /></struct><struct name="Graphics"><item name="renderSetupFilePath" value=".\GameData\renderSetup.xml" /></struct></config>' -Encoding utf8
        New-Item -ItemType Directory -Path $logicRoot | Out-Null
        Set-Content -LiteralPath (Join-Path $logicRoot 'main.xml') -Value '<ft />' -Encoding utf8
        Set-Content -LiteralPath $renderSetupPath -Value '<renderSetup />' -Encoding utf8

        Push-Location -LiteralPath $projectRoot
        try {
            & $script:StaticValidatorPath -ProjectRoot '.' -AllProjectFiles -SkipXrsCompilation -ReportPath $reportPath | Out-Null
        }
        finally {
            Pop-Location
        }

        (Get-Content -Raw -LiteralPath $reportPath | ConvertFrom-Json).status | Should -Be 'success'
    }

    It 'marks XRS validation inconclusive when no matching runtime compiler is available' {
        $projectRoot = Join-Path $TestDrive 'missing-compiler-project'
        $logicRoot = Join-Path $projectRoot 'GameData' 'Logic'
        $bundleRoot = Join-Path $TestDrive 'empty-xr-bundle'

        New-Item -ItemType Directory -Path $logicRoot, $bundleRoot -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $projectRoot 'project.manifest') -Value '<Project><Framework currentVersion="1.2.3.4" /></Project>' -Encoding utf8
        Set-Content -LiteralPath (Join-Path $projectRoot 'project.mwprj') -Value '<project currentRunCfg="desktop"><runcfg name="desktop" engineConfig="./config.xml" /></project>' -Encoding utf8
        Set-Content -LiteralPath (Join-Path $projectRoot 'config.xml') -Value '<config version="1.0"><struct name="Scene"><item name="logic" value="./GameData/Logic/main.xml" /></struct><struct name="Graphics"><item name="renderSetupFilePath" value="./GameData/renderSetup.xml" /></struct></config>' -Encoding utf8
        Set-Content -LiteralPath (Join-Path $logicRoot 'main.xml') -Value '<ft />' -Encoding utf8
        Set-Content -LiteralPath (Join-Path $projectRoot 'GameData' 'renderSetup.xml') -Value '<renderSetup />' -Encoding utf8
        Set-Content -LiteralPath (Join-Path $logicRoot 'logic.xrs') -Value 'namespace MissingCompiler { class Scene {} }' -Encoding utf8

        $output = & $script:PwshExecutablePath -NoProfile -File $script:StaticValidatorPath -ProjectRoot $projectRoot -AllProjectFiles -XrBundleRoot $bundleRoot 2>&1

        $LASTEXITCODE | Should -Be 2
        ($output -join "`n") | Should -Match 'STATUS=inconclusive'
        ($output -join "`n") | Should -Match 'XRS_CHECKED=1'
        ($output -join "`n") | Should -Match 'XRS_VALIDATION=unavailable'
        ($output -join "`n") | Should -Match 'WARNING_COUNT=1'
    }

    Context 'exercises internal validator helpers directly for coverage' {
        BeforeEach {
            $script:CoverageProjectRoot = Join-Path $TestDrive 'coverage-project'
            $script:CoverageLogicRoot = Join-Path $script:CoverageProjectRoot 'GameData' 'Logic'
            $script:CoverageUserLogicRoot = Join-Path $script:CoverageLogicRoot 'user'
            $script:CoverageReportPath = Join-Path $TestDrive 'validator-report.json'
            $script:CoverageBundleRoot = Join-Path $TestDrive 'xr-bundle'
            $script:CoverageCompilerPath = Join-Path $script:CoverageBundleRoot 'Runtime' 'XR_1.2.3.4' 'Apps' 'xrviewer' 'FTSceneManager.dll'
            $script:CoverageOutsidePath = Join-Path $TestDrive 'outside.xml'

            New-Item -ItemType Directory -Path $script:CoverageUserLogicRoot, (Split-Path -Parent $script:CoverageCompilerPath) -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $script:CoverageProjectRoot 'project.manifest') -Value '<Project><Framework currentVersion="1.2.3.4" /></Project>' -Encoding utf8
            Set-Content -LiteralPath (Join-Path $script:CoverageProjectRoot 'project.mwprj') -Value '<project currentRunCfg="desktop"><runcfg name="desktop" engineConfig="./config.xml" /></project>' -Encoding utf8
            Set-Content -LiteralPath (Join-Path $script:CoverageProjectRoot 'config.xml') -Value '<config version="1.0"><struct name="Scene"><item name="logic" value="./GameData/Logic/user/root.xml" /></struct><struct name="Graphics"><item name="renderSetupFilePath" value="./GameData/renderSetup.xml" /></struct></config>' -Encoding utf8
            Set-Content -LiteralPath (Join-Path $script:CoverageUserLogicRoot 'root.xml') -Value '<ft><include name="child.xml" /><include name="user\shared.xml" /></ft>' -Encoding utf8
            Set-Content -LiteralPath (Join-Path $script:CoverageLogicRoot 'child.xml') -Value '<ft />' -Encoding utf8
            Set-Content -LiteralPath (Join-Path $script:CoverageLogicRoot 'shared.xml') -Value '<ft />' -Encoding utf8
            Set-Content -LiteralPath (Join-Path $script:CoverageUserLogicRoot 'shared.xml') -Value '<ft />' -Encoding utf8
            Set-Content -LiteralPath (Join-Path $script:CoverageProjectRoot 'GameData' 'renderSetup.xml') -Value '<renderSetup />' -Encoding utf8
            Set-Content -LiteralPath (Join-Path $script:CoverageUserLogicRoot 'handler.xrs') -Value 'namespace Coverage { class Handler {} }' -Encoding utf8
            Set-Content -LiteralPath $script:CoverageOutsidePath -Value '<ft />' -Encoding utf8
            New-Item -ItemType File -Path $script:CoverageCompilerPath -Force | Out-Null

            . $script:StaticValidatorPath -ProjectRoot $script:CoverageProjectRoot -ChangedPath (Join-Path $script:CoverageProjectRoot 'GameData' 'Logic' 'user') -SkipXrsCompilation -ReportPath $script:CoverageReportPath
        }

        It 'produces an inconclusive validator report when in-scope XRS compilation is skipped' {
            (Get-Content -Raw -LiteralPath $script:CoverageReportPath | ConvertFrom-Json).status | Should -Be 'inconclusive'
        }

        It 'flags whether a path lies within the project root' {
            (Test-PathWithinRoot -Path (Join-Path $script:CoverageUserLogicRoot 'root.xml') -Root $script:CoverageProjectRoot) | Should -BeTrue
            (Test-PathWithinRoot -Path $script:CoverageOutsidePath -Root $script:CoverageProjectRoot) | Should -BeFalse
        }

        It 'treats a root with different drive-letter or path casing as the same location on Windows' -Skip:(-not $IsWindows) {
            $differentlyCasedRoot = $script:CoverageProjectRoot.ToLowerInvariant()

            (Test-PathWithinRoot -Path (Join-Path $script:CoverageUserLogicRoot 'root.xml') -Root $differentlyCasedRoot) | Should -BeTrue
            (Test-PathWithinRoot -Path $differentlyCasedRoot -Root $differentlyCasedRoot) | Should -BeTrue
        }

        It 'preserves exact-case checks when the supplied root uses different casing on Windows' -Skip:(-not $IsWindows) {
            $differentlyCasedRoot = $script:CoverageLogicRoot.ToLowerInvariant()

            (Test-ExactCasePath -Path (Join-Path $script:CoverageLogicRoot 'child.xml') -Root $differentlyCasedRoot) | Should -BeTrue
            (Test-ExactCasePath -Path (Join-Path $script:CoverageLogicRoot 'CHILD.xml') -Root $differentlyCasedRoot) | Should -BeFalse
        }

        It 'resolves a changed path relative to the current PowerShell location and leaves an outside path untouched' {
            Push-Location -LiteralPath $script:CoverageProjectRoot
            try {
                (Resolve-ChangedPath -Path 'GameData\Logic\user\root.xml') | Should -Be (Join-Path $script:CoverageUserLogicRoot 'root.xml')
            }
            finally {
                Pop-Location
            }
            (Resolve-ChangedPath -Path $script:CoverageOutsidePath) | Should -Be $script:CoverageOutsidePath
        }

        It 'resolves project-relative paths and rejects empty or root-escaping input' {
            (Resolve-ProjectPath -Path '.\GameData\renderSetup.xml' -BasePath $script:CoverageProjectRoot -Root $script:CoverageProjectRoot) | Should -Be (Join-Path $script:CoverageProjectRoot 'GameData' 'renderSetup.xml')
            (Resolve-ProjectPath -Path '' -BasePath $script:CoverageProjectRoot -Root $script:CoverageProjectRoot) | Should -Be ''
            (Resolve-ProjectPath -Path (Join-Path $script:CoverageProjectRoot 'config.xml') -BasePath $script:CoverageProjectRoot -Root $script:CoverageProjectRoot) | Should -Be (Join-Path $script:CoverageProjectRoot 'config.xml')
            (Resolve-ProjectPath -Path '..\outside.xml' -BasePath $script:CoverageProjectRoot -Root $script:CoverageProjectRoot) | Should -Be ''
        }

        It 'returns an empty value when the config document is missing' {
            (Get-ConfigStructItemValue -Document $null -StructName 'Scene' -ItemName 'logic') | Should -Be ''
        }

        It 'tracks only in-root project files and reports the rest as errors' {
            $fileSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
            Add-FileToSet -FileSet $fileSet -Path (Join-Path $script:CoverageUserLogicRoot 'root.xml') -Root $script:CoverageProjectRoot
            Add-FileToSet -FileSet $fileSet -Path $script:CoverageOutsidePath -Root $script:CoverageProjectRoot
            Add-FileToSet -FileSet $fileSet -Path (Join-Path $script:CoverageProjectRoot 'missing.xml') -Root $script:CoverageProjectRoot

            $fileSet.Count | Should -Be 1
            $script:Errors.Count | Should -Be 2
        }

        It 'confirms exact on-disk casing for files and directories' {
            (Test-ExactCasePath -Path (Join-Path $script:CoverageLogicRoot 'child.xml') -Root $script:CoverageLogicRoot) | Should -BeTrue
            (Test-ExactCasePath -Path (Join-Path $script:CoverageLogicRoot 'CHILD.xml') -Root $script:CoverageLogicRoot) | Should -BeFalse
            (Test-ExactCasePath -Path (Join-Path $script:CoverageUserLogicRoot 'shared.xml') -Root $script:CoverageLogicRoot) | Should -BeTrue
            (Test-ExactCasePath -Path (Join-Path $script:CoverageLogicRoot 'User' 'shared.xml') -Root $script:CoverageLogicRoot) | Should -BeFalse
            (Test-ExactCasePath -Path $script:CoverageLogicRoot -Root $script:CoverageLogicRoot) | Should -BeTrue
        }

        It 'discovers the configured XR bundle root' {
            (Get-XrBundleRoots -ConfiguredRoot $script:CoverageBundleRoot) | Should -Contain $script:CoverageBundleRoot
        }

        It 'resolves the XRS compiler assembly for a valid framework version' {
            (Resolve-XrsCompilerAssembly -FrameworkVersion '1.2.3.4' -ConfiguredRoot $script:CoverageBundleRoot) | Should -Be $script:CoverageCompilerPath
        }

        It 'rejects a malformed framework version when resolving the XRS compiler assembly' {
            (Resolve-XrsCompilerAssembly -FrameworkVersion '1.2.alpha.4' -ConfiguredRoot $script:CoverageBundleRoot) | Should -BeNullOrEmpty
        }

        It 'rejects a resolved compiler path that escapes the runtime root' {
            $escapedCompilerPath = Join-Path $script:CoverageBundleRoot 'outside' 'Apps' 'xrviewer' 'FTSceneManager.dll'
            $escapeVersion = '1.2.3.4{0}..{0}..{0}outside' -f [System.IO.Path]::DirectorySeparatorChar
            New-Item -ItemType Directory -Path (Split-Path -Parent $escapedCompilerPath) -Force | Out-Null
            New-Item -ItemType File -Path $escapedCompilerPath -Force | Out-Null

            (Resolve-XrsCompilerAssembly -FrameworkVersion $escapeVersion -ConfiguredRoot $script:CoverageBundleRoot) | Should -BeNullOrEmpty
        }

        It 'reports a local include that does not resolve to a file' {
            $missingIncludeDocument = Get-XmlDocument -Path (Join-Path $script:CoverageUserLogicRoot 'root.xml')
            $missingIncludeDocument.SelectSingleNode('//*[local-name()="include"]').SetAttribute('name', 'missing.xml')

            [void](Get-LocalIncludeTargets -Document $missingIncludeDocument -SourcePath (Join-Path $script:CoverageUserLogicRoot 'root.xml') -Root $script:CoverageProjectRoot)

            $script:Errors.Count | Should -Be 1
        }

        It 'reports a local include that escapes the runtime logic root' {
            $escapingIncludeDocument = Get-XmlDocument -Path (Join-Path $script:CoverageUserLogicRoot 'root.xml')
            $escapingIncludeDocument.SelectSingleNode('//*[local-name()="include"]').SetAttribute('name', '../outside.xml')

            [void](Get-LocalIncludeTargets -Document $escapingIncludeDocument -SourcePath (Join-Path $script:CoverageUserLogicRoot 'root.xml') -Root $script:CoverageProjectRoot)

            $script:Errors.Count | Should -Be 1
        }

        It 'reports a local include given as an absolute path' {
            $rootedIncludeDocument = Get-XmlDocument -Path (Join-Path $script:CoverageUserLogicRoot 'root.xml')
            $rootedIncludeDocument.SelectSingleNode('//*[local-name()="include"]').SetAttribute('name', $script:CoverageOutsidePath)

            [void](Get-LocalIncludeTargets -Document $rootedIncludeDocument -SourcePath (Join-Path $script:CoverageUserLogicRoot 'root.xml') -Root $script:CoverageProjectRoot)

            $script:Errors.Count | Should -Be 1
        }

        It 'records a validation warning' {
            Add-ValidationWarning -Path $script:CoverageOutsidePath -Message 'coverage warning'
            $script:Warnings.Count | Should -Be 1
        }
    }

    It 'fails changed-path validation when a nested include chain reaches a missing file' {
        $projectRoot = Join-Path $TestDrive 'nested-include-project'
        $logicRoot = Join-Path $projectRoot 'GameData' 'Logic'
        $userLogicRoot = Join-Path $logicRoot 'user'

        New-Item -ItemType Directory -Path $userLogicRoot -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $projectRoot 'project.manifest') -Value '<Project><Framework currentVersion="1.2.3.4" /></Project>' -Encoding utf8
        Set-Content -LiteralPath (Join-Path $projectRoot 'project.mwprj') -Value '<project currentRunCfg="desktop"><runcfg name="desktop" engineConfig="./config.xml" /></project>' -Encoding utf8
        Set-Content -LiteralPath (Join-Path $projectRoot 'config.xml') -Value '<config version="1.0"><struct name="Scene"><item name="logic" value="./GameData/Logic/user/root.xml" /></struct><struct name="Graphics"><item name="renderSetupFilePath" value="./GameData/renderSetup.xml" /></struct></config>' -Encoding utf8
        Set-Content -LiteralPath (Join-Path $userLogicRoot 'root.xml') -Value '<ft><include name="child.xml" /></ft>' -Encoding utf8
        Set-Content -LiteralPath (Join-Path $logicRoot 'child.xml') -Value '<ft><include name="nested\missing.xml" /></ft>' -Encoding utf8
        Set-Content -LiteralPath (Join-Path $projectRoot 'GameData' 'renderSetup.xml') -Value '<renderSetup />' -Encoding utf8

        $output = & $script:PwshExecutablePath -NoProfile -File $script:StaticValidatorPath -ProjectRoot $projectRoot -ChangedPath (Join-Path $projectRoot 'GameData' 'Logic' 'user' 'root.xml') -SkipXrsCompilation 2>&1

        $LASTEXITCODE | Should -Be 1
        ($output -join "`n") | Should -Match 'STATUS=failed'
        ($output -join "`n") | Should -Match "Local include 'nested\\missing\.xml' does not resolve to a file\."
    }

    It 'fails changed-path validation when XML includes form a cycle' {
        $projectRoot = Join-Path $TestDrive 'cyclic-include-project'
        $logicRoot = Join-Path $projectRoot 'GameData' 'Logic'
        $userLogicRoot = Join-Path $logicRoot 'user'

        New-Item -ItemType Directory -Path $userLogicRoot -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $projectRoot 'project.manifest') -Value '<Project><Framework currentVersion="1.2.3.4" /></Project>' -Encoding utf8
        Set-Content -LiteralPath (Join-Path $projectRoot 'project.mwprj') -Value '<project currentRunCfg="desktop"><runcfg name="desktop" engineConfig="./config.xml" /></project>' -Encoding utf8
        Set-Content -LiteralPath (Join-Path $projectRoot 'config.xml') -Value '<config version="1.0"><struct name="Scene"><item name="logic" value="./GameData/Logic/user/root.xml" /></struct><struct name="Graphics"><item name="renderSetupFilePath" value="./GameData/renderSetup.xml" /></struct></config>' -Encoding utf8
        Set-Content -LiteralPath (Join-Path $userLogicRoot 'root.xml') -Value '<ft><include name="child.xml" /></ft>' -Encoding utf8
        Set-Content -LiteralPath (Join-Path $logicRoot 'child.xml') -Value '<ft><include name="user/root.xml" /></ft>' -Encoding utf8
        Set-Content -LiteralPath (Join-Path $projectRoot 'GameData' 'renderSetup.xml') -Value '<renderSetup />' -Encoding utf8

        $output = & $script:PwshExecutablePath -NoProfile -File $script:StaticValidatorPath -ProjectRoot $projectRoot -ChangedPath (Join-Path $projectRoot 'GameData' 'Logic' 'user' 'root.xml') -SkipXrsCompilation 2>&1

        $LASTEXITCODE | Should -Be 1
        ($output -join "`n") | Should -Match 'STATUS=failed'
        ($output -join "`n") | Should -Match 'Local include cycle detected: (root\.xml -> child\.xml -> root\.xml|child\.xml -> root\.xml -> child\.xml)\.'
    }

    It 'recursively validates scene logic includes when changed-path validation starts from project metadata' {
        foreach ($changedFile in @('config.xml', 'project.mwprj')) {
            $projectRoot = Join-Path $TestDrive ("metadata-nested-include-project-{0}" -f [System.IO.Path]::GetFileNameWithoutExtension($changedFile))
            $logicRoot = Join-Path $projectRoot 'GameData' 'Logic'
            $userLogicRoot = Join-Path $logicRoot 'user'

            New-Item -ItemType Directory -Path $userLogicRoot -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $projectRoot 'project.manifest') -Value '<Project><Framework currentVersion="1.2.3.4" /></Project>' -Encoding utf8
            Set-Content -LiteralPath (Join-Path $projectRoot 'project.mwprj') -Value '<project currentRunCfg="desktop"><runcfg name="desktop" engineConfig="./config.xml" /></project>' -Encoding utf8
            Set-Content -LiteralPath (Join-Path $projectRoot 'config.xml') -Value '<config version="1.0"><struct name="Scene"><item name="logic" value="./GameData/Logic/user/root.xml" /></struct><struct name="Graphics"><item name="renderSetupFilePath" value="./GameData/renderSetup.xml" /></struct></config>' -Encoding utf8
            Set-Content -LiteralPath (Join-Path $userLogicRoot 'root.xml') -Value '<ft><include name="child.xml" /></ft>' -Encoding utf8
            Set-Content -LiteralPath (Join-Path $logicRoot 'child.xml') -Value '<ft><include name="nested\missing.xml" /></ft>' -Encoding utf8
            Set-Content -LiteralPath (Join-Path $projectRoot 'GameData' 'renderSetup.xml') -Value '<renderSetup />' -Encoding utf8

            $output = & $script:PwshExecutablePath -NoProfile -File $script:StaticValidatorPath -ProjectRoot $projectRoot -ChangedPath (Join-Path $projectRoot $changedFile) -SkipXrsCompilation 2>&1

            $LASTEXITCODE | Should -Be 1
            ($output -join "`n") | Should -Match 'STATUS=failed'
            ($output -join "`n") | Should -Match "Local include 'nested\\missing\.xml' does not resolve to a file\."
        }
    }

    It 'counts XML files added during changed-path expansion in the validation summary' {
        $projectRoot = Join-Path $TestDrive 'xml-summary-project'
        $logicRoot = Join-Path $projectRoot 'GameData' 'Logic'
        $userLogicRoot = Join-Path $logicRoot 'user'

        New-Item -ItemType Directory -Path $userLogicRoot -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $projectRoot 'project.manifest') -Value '<Project><Framework currentVersion="1.2.3.4" /></Project>' -Encoding utf8
        Set-Content -LiteralPath (Join-Path $projectRoot 'project.mwprj') -Value '<project currentRunCfg="desktop"><runcfg name="desktop" engineConfig="./config.xml" /></project>' -Encoding utf8
        Set-Content -LiteralPath (Join-Path $projectRoot 'config.xml') -Value '<config version="1.0"><struct name="Scene"><item name="logic" value="./GameData/Logic/user/root.xml" /></struct><struct name="Graphics"><item name="renderSetupFilePath" value="./GameData/renderSetup.xml" /></struct></config>' -Encoding utf8
        Set-Content -LiteralPath (Join-Path $userLogicRoot 'root.xml') -Value '<ft><include name="child.xml" /></ft>' -Encoding utf8
        Set-Content -LiteralPath (Join-Path $logicRoot 'child.xml') -Value '<ft />' -Encoding utf8
        Set-Content -LiteralPath (Join-Path $projectRoot 'GameData' 'renderSetup.xml') -Value '<renderSetup />' -Encoding utf8

        $output = & $script:PwshExecutablePath -NoProfile -File $script:StaticValidatorPath -ProjectRoot $projectRoot -ChangedPath (Join-Path $projectRoot 'config.xml') -SkipXrsCompilation 2>&1

        $LASTEXITCODE | Should -Be 0
        ($output -join "`n") | Should -Match 'STATUS=success'
        ($output -join "`n") | Should -Match 'XML_CHECKED=6'
    }

    It 'fails validation when the framework version is not a four-part numeric value' {
        $projectRoot = Join-Path $TestDrive 'invalid-framework-version-project'
        $logicRoot = Join-Path $projectRoot 'GameData' 'Logic'

        New-Item -ItemType Directory -Path $logicRoot -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $projectRoot 'project.manifest') -Value '<Project><Framework currentVersion="1.2.alpha.4" /></Project>' -Encoding utf8
        Set-Content -LiteralPath (Join-Path $projectRoot 'project.mwprj') -Value '<project currentRunCfg="desktop"><runcfg name="desktop" engineConfig="./config.xml" /></project>' -Encoding utf8
        Set-Content -LiteralPath (Join-Path $projectRoot 'config.xml') -Value '<config version="1.0"><struct name="Scene"><item name="logic" value="./GameData/Logic/main.xml" /></struct><struct name="Graphics"><item name="renderSetupFilePath" value="./GameData/renderSetup.xml" /></struct></config>' -Encoding utf8
        Set-Content -LiteralPath (Join-Path $logicRoot 'main.xml') -Value '<ft />' -Encoding utf8
        Set-Content -LiteralPath (Join-Path $projectRoot 'GameData' 'renderSetup.xml') -Value '<renderSetup />' -Encoding utf8

        $output = & $script:PwshExecutablePath -NoProfile -File $script:StaticValidatorPath -ProjectRoot $projectRoot -AllProjectFiles -SkipXrsCompilation 2>&1

        $LASTEXITCODE | Should -Be 1
        ($output -join "`n") | Should -Match 'STATUS=failed'
        ($output -join "`n") | Should -Match "Framework currentVersion '1\.2\.alpha\.4' must be a four-part numeric version\."
    }

    It 'reports malformed XML without starting XRViewer' {
        $projectRoot = Join-Path $TestDrive 'invalid-xml-project'
        New-Item -ItemType Directory -Path $projectRoot | Out-Null
        Set-Content -LiteralPath (Join-Path $projectRoot 'project.manifest') -Value '<Project><Framework currentVersion="0.0.0.0" /></Project>' -Encoding utf8
        Set-Content -LiteralPath (Join-Path $projectRoot 'project.mwprj') -Value '<project />' -Encoding utf8
        Set-Content -LiteralPath (Join-Path $projectRoot 'config.xml') -Value '<config>' -Encoding utf8

        $output = & $script:PwshExecutablePath -NoProfile -File $script:StaticValidatorPath -ProjectRoot $projectRoot -AllProjectFiles -SkipXrsCompilation 2>&1

        $LASTEXITCODE | Should -Be 1
        ($output -join "`n") | Should -Match 'STATUS=failed'
        ($output -join "`n") | Should -Match 'XML parse error'
    }

    It 'fails validation when runtime entry links are missing' {
        $projectRoot = Join-Path $TestDrive 'missing-runtime-links-project'
        New-Item -ItemType Directory -Path $projectRoot | Out-Null
        Set-Content -LiteralPath (Join-Path $projectRoot 'project.manifest') -Value '<Project><Framework currentVersion="0.0.0.0" /></Project>' -Encoding utf8
        Set-Content -LiteralPath (Join-Path $projectRoot 'project.mwprj') -Value '<project />' -Encoding utf8
        Set-Content -LiteralPath (Join-Path $projectRoot 'config.xml') -Value '<config version="1.0" />' -Encoding utf8

        $output = & $script:PwshExecutablePath -NoProfile -File $script:StaticValidatorPath -ProjectRoot $projectRoot -AllProjectFiles -SkipXrsCompilation 2>&1

        $LASTEXITCODE | Should -Be 1
        ($output -join "`n") | Should -Match 'STATUS=failed'
        ($output -join "`n") | Should -Match 'currentRunCfg'
    }
}