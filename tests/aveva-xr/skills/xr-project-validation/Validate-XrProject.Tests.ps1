#!/usr/bin/env pwsh
# Copyright (c) AVEVA.
# SPDX-License-Identifier: MIT
#Requires -Modules Pester

BeforeAll {
    $script:RepoRoot = Join-Path $PSScriptRoot '..' '..' '..' '..'
    $script:ValidatorPath = Join-Path $script:RepoRoot 'plugins' 'aveva-xr' 'skills' 'xr-project-validation' 'scripts' 'Validate-XrProject.ps1'
    $script:PwshExecutablePath = (Get-Command -Name 'pwsh' -ErrorAction Stop | Select-Object -First 1).Source

    function Invoke-XrValidatorCli {
        param(
            [Parameter(ValueFromRemainingArguments = $true)]
            [string[]]$ArgumentList
        )

        $output = & $script:PwshExecutablePath -NoProfile -File $script:ValidatorPath @ArgumentList 2>&1
        [PSCustomObject]@{
            ExitCode = $LASTEXITCODE
            Output   = @($output)
        }
    }

    function Initialize-XrProjectFixture {
        param(
            [Parameter(Mandatory = $true)]
            [string]$ProjectRoot,

            [Parameter(Mandatory = $true)]
            [string]$RootXmlContent,

            [hashtable]$AdditionalFiles = @{}
        )

        $logicRoot = Join-Path $ProjectRoot 'GameData' 'Logic'
        $userLogicRoot = Join-Path $logicRoot 'user'
        New-Item -ItemType Directory -Path $userLogicRoot -Force | Out-Null

        Set-Content -LiteralPath (Join-Path $ProjectRoot 'project.manifest') -Value '<Project><Framework currentVersion="1.2.3.4" /></Project>' -Encoding utf8
        Set-Content -LiteralPath (Join-Path $ProjectRoot 'project.mwprj') -Value '<project currentRunCfg="desktop"><runcfg name="desktop" engineConfig="./config.xml" /></project>' -Encoding utf8
        Set-Content -LiteralPath (Join-Path $ProjectRoot 'config.xml') -Value '<config version="1.0"><struct name="Scene"><item name="logic" value="./GameData/Logic/user/root.xml" /></struct><struct name="Graphics"><item name="renderSetupFilePath" value="./GameData/renderSetup.xml" /></struct></config>' -Encoding utf8
        Set-Content -LiteralPath (Join-Path $userLogicRoot 'root.xml') -Value $RootXmlContent -Encoding utf8
        Set-Content -LiteralPath (Join-Path $ProjectRoot 'GameData' 'renderSetup.xml') -Value '<renderSetup />' -Encoding utf8

        foreach ($relativePath in $AdditionalFiles.Keys) {
            $targetPath = Join-Path $ProjectRoot $relativePath
            $parentPath = Split-Path -Parent $targetPath
            New-Item -ItemType Directory -Path $parentPath -Force | Out-Null
            Set-Content -LiteralPath $targetPath -Value $AdditionalFiles[$relativePath] -Encoding utf8
        }
    }

    function New-TestXrsCompilerAssembly {
        param(
            [Parameter(Mandatory = $true)]
            [string]$AssemblyPath
        )

        $parentPath = Split-Path -Parent $AssemblyPath
        New-Item -ItemType Directory -Path $parentPath -Force | Out-Null
        Add-Type -TypeDefinition @"
using System;
using System.IO;
using System.Text;

namespace studioft.xrs
{
    public sealed class Runtime
    {
        public void AddMethodsFromStream(string path, Stream stream)
        {
            using var reader = new StreamReader(stream, Encoding.UTF8, true, 1024, true);
            if (reader.ReadToEnd().Contains("FAIL", StringComparison.Ordinal))
            {
                throw new InvalidOperationException("synthetic compile failure");
            }
        }
    }
}
"@ -OutputAssembly $AssemblyPath | Out-Null
    }
}

Describe 'Validate-XrProject' -Tag 'Unit' {
    It 'resolves a relative project root against the current PowerShell location' {
        $projectRoot = Join-Path $TestDrive 'relative-project-root'
        $reportPath = Join-Path $TestDrive 'relative-project-root-report.json'

        Initialize-XrProjectFixture -ProjectRoot $projectRoot -RootXmlContent '<ft />'

        Push-Location -LiteralPath $projectRoot
        try {
            $result = Invoke-XrValidatorCli -ProjectRoot '.' -AllProjectFiles -SkipXrsCompilation -ReportPath $reportPath
        }
        finally {
            Pop-Location
        }

        $result.ExitCode | Should -Be 0
        (Get-Content -Raw -LiteralPath $reportPath | ConvertFrom-Json).status | Should -Be 'success'
    }

    It 'writes a report to the current location when ReportPath is only a file name' {
        $projectRoot = Join-Path $TestDrive 'report-file-name-project'
        $reportFileName = 'validator-report.json'
        $reportPath = Join-Path $TestDrive $reportFileName

        Initialize-XrProjectFixture -ProjectRoot $projectRoot -RootXmlContent '<ft />'

        Push-Location -LiteralPath $TestDrive
        try {
            $result = Invoke-XrValidatorCli -ProjectRoot $projectRoot -AllProjectFiles -SkipXrsCompilation -ReportPath $reportFileName
        }
        finally {
            Pop-Location
        }

        $result.ExitCode | Should -Be 0
        Test-Path -LiteralPath $reportPath -PathType Leaf | Should -BeTrue
        (Get-Content -Raw -LiteralPath $reportPath | ConvertFrom-Json).status | Should -Be 'success'
    }

    It 'validates the whole project when ChangedPath is omitted' {
        $projectRoot = Join-Path $TestDrive 'implicit-all-project-files'

        Initialize-XrProjectFixture -ProjectRoot $projectRoot -RootXmlContent '<ft />'

        $result = Invoke-XrValidatorCli -ProjectRoot $projectRoot -SkipXrsCompilation

        $result.ExitCode | Should -Be 0
        ($result.Output -join "`n") | Should -Match 'STATUS=success'
        ($result.Output -join "`n") | Should -Match 'SCOPE=all-project-source-files'
    }

    It 'includes uppercase XRS files during whole-project validation' {
        $projectRoot = Join-Path $TestDrive 'uppercase-all-project-xrs'

        Initialize-XrProjectFixture -ProjectRoot $projectRoot -RootXmlContent '<ft />' -AdditionalFiles @{
            'GameData/Logic/user/logic.XRS' = 'namespace Uppercase { class Scene {} }'
        }

        $result = Invoke-XrValidatorCli -ProjectRoot $projectRoot -AllProjectFiles -SkipXrsCompilation

        $result.ExitCode | Should -Be 2
        ($result.Output -join "`n") | Should -Match 'STATUS=inconclusive'
        ($result.Output -join "`n") | Should -Match 'XRS_CHECKED=1'
        ($result.Output -join "`n") | Should -Match 'XRS_VALIDATION=skipped'
    }

    It 'keeps an explicitly empty ChangedPath list scoped to changed-files validation' {
        $projectRoot = Join-Path $TestDrive 'explicit-empty-changed-path-project'

        Initialize-XrProjectFixture -ProjectRoot $projectRoot -RootXmlContent '<ft />' -AdditionalFiles @{
            'GameData/Logic/broken.xml' = '<ft>'
        }

        $output = & $script:PwshExecutablePath -NoProfile -Command "& '$script:ValidatorPath' -ProjectRoot '$projectRoot' -ChangedPath @() -SkipXrsCompilation" 2>&1

        $LASTEXITCODE | Should -Be 0
        ($output -join "`n") | Should -Match 'STATUS=success'
        ($output -join "`n") | Should -Match 'SCOPE=changed-files'
        ($output -join "`n") | Should -Not -Match 'broken\.xml'
    }

    It 'writes a failed report when validation setup fails before completion' {
        $missingProjectRoot = Join-Path $TestDrive 'missing-project-root'
        $reportPath = Join-Path $TestDrive 'setup-failure-report.json'

        $result = Invoke-XrValidatorCli -ProjectRoot $missingProjectRoot -AllProjectFiles -SkipXrsCompilation -ReportPath $reportPath

        $result.ExitCode | Should -Be 1
        ($result.Output -join "`n") | Should -Match 'STATUS=failed'
        Test-Path -LiteralPath $reportPath -PathType Leaf | Should -BeTrue
        $report = Get-Content -Raw -LiteralPath $reportPath | ConvertFrom-Json
        $report.status | Should -Be 'failed'
        $report.errors.Count | Should -Be 1
        $report.errors[0].Message | Should -Match 'Validation setup error:'
    }

    It 'returns the validation result when the report path cannot be written' {
        $projectRoot = Join-Path $TestDrive 'report-write-warning-project'
        $reportPath = Join-Path $TestDrive 'report-output'

        Initialize-XrProjectFixture -ProjectRoot $projectRoot -RootXmlContent '<ft />'
        New-Item -ItemType Directory -Path $reportPath -Force | Out-Null

        $result = Invoke-XrValidatorCli -ProjectRoot $projectRoot -AllProjectFiles -SkipXrsCompilation -ReportPath $reportPath

        $result.ExitCode | Should -Be 0
        ($result.Output -join "`n") | Should -Match 'STATUS=success'
        ($result.Output -join "`n") | Should -Match 'WARNING_COUNT=1'
        @($result.Output | Where-Object { $_ -like 'WARNING=*' }).Count | Should -Be 1
        ($result.Output -join "`n") | Should -Match 'Unable to write validation report:'
    }

    It 'fails when a nested include chain reaches a missing file' {
        $projectRoot = Join-Path $TestDrive 'nested-include-project'
        Initialize-XrProjectFixture -ProjectRoot $projectRoot -RootXmlContent '<ft><include name="child.xml" /></ft>' -AdditionalFiles @{
            'GameData/Logic/child.xml' = '<ft><include name="nested/missing.xml" /></ft>'
        }

        $result = Invoke-XrValidatorCli -ProjectRoot $projectRoot -ChangedPath (Join-Path $projectRoot 'GameData' 'Logic' 'user' 'root.xml') -SkipXrsCompilation

        $result.ExitCode | Should -Be 1
        ($result.Output -join "`n") | Should -Match 'STATUS=failed'
        ($result.Output -join "`n") | Should -Match "Local include 'nested[/\\\\]missing\.xml' does not resolve to a file\."
    }

    It 'validates local includes whose extension casing is uppercase' {
        $projectRoot = Join-Path $TestDrive 'uppercase-include-extension-project'
        Initialize-XrProjectFixture -ProjectRoot $projectRoot -RootXmlContent '<ft><include name="child.XML" /></ft>' -AdditionalFiles @{
            'GameData/Logic/child.XML' = '<ft />'
        }

        $result = Invoke-XrValidatorCli -ProjectRoot $projectRoot -ChangedPath (Join-Path $projectRoot 'GameData' 'Logic' 'user' 'root.xml') -SkipXrsCompilation

        $result.ExitCode | Should -Be 0
        ($result.Output -join "`n") | Should -Match 'STATUS=success'
        ($result.Output -join "`n") | Should -Match 'XML_CHECKED=6'
    }

    It 'fails when XML includes form a cycle' {
        $projectRoot = Join-Path $TestDrive 'cyclic-include-project'
        Initialize-XrProjectFixture -ProjectRoot $projectRoot -RootXmlContent '<ft><include name="child.xml" /></ft>' -AdditionalFiles @{
            'GameData/Logic/child.xml' = '<ft><include name="user/root.xml" /></ft>'
        }

        $result = Invoke-XrValidatorCli -ProjectRoot $projectRoot -ChangedPath (Join-Path $projectRoot 'GameData' 'Logic' 'user' 'root.xml') -SkipXrsCompilation

        $result.ExitCode | Should -Be 1
        ($result.Output -join "`n") | Should -Match 'STATUS=failed'
        ($result.Output -join "`n") | Should -Match 'Local include cycle detected: (root\.xml -> child\.xml -> root\.xml|child\.xml -> root\.xml -> child\.xml)\.'
    }

    It 'returns inconclusive when a local include requires runtime expression resolution' {
        $projectRoot = Join-Path $TestDrive 'dynamic-include-project'
        Initialize-XrProjectFixture -ProjectRoot $projectRoot -RootXmlContent '<ft><include name="shared[@slot].xml" /></ft>'

        $result = Invoke-XrValidatorCli -ProjectRoot $projectRoot -ChangedPath (Join-Path $projectRoot 'GameData' 'Logic' 'user' 'root.xml') -SkipXrsCompilation

        $result.ExitCode | Should -Be 2
        ($result.Output -join "`n") | Should -Match 'STATUS=inconclusive'
        ($result.Output -join "`n") | Should -Match 'WARNING_COUNT=1'
        ($result.Output -join "`n") | Should -Match "Local include 'shared\[@slot\]\.xml' uses runtime expression syntax and could not be statically resolved\."
    }

    It 'fails when the referenced render setup XML uses the wrong root element' {
        $projectRoot = Join-Path $TestDrive 'invalid-render-setup-project'
        Initialize-XrProjectFixture -ProjectRoot $projectRoot -RootXmlContent '<ft />' -AdditionalFiles @{
            'GameData/renderSetup.xml' = '<config />'
        }

        $result = Invoke-XrValidatorCli -ProjectRoot $projectRoot -ChangedPath (Join-Path $projectRoot 'GameData' 'Logic' 'user' 'root.xml') -SkipXrsCompilation

        $result.ExitCode | Should -Be 1
        ($result.Output -join "`n") | Should -Match 'STATUS=failed'
        ($result.Output -join "`n") | Should -Match 'The referenced render setup XML must use a renderSetup root element\.'
    }

    It 'ignores include elements in non-FT XML families during changed-path validation' {
        $projectRoot = Join-Path $TestDrive 'non-ft-include-project'
        Initialize-XrProjectFixture -ProjectRoot $projectRoot -RootXmlContent '<ft />' -AdditionalFiles @{
            'GameData/renderSetup.xml' = '<renderSetup><include name="missing.xml" /></renderSetup>'
        }

        $result = Invoke-XrValidatorCli -ProjectRoot $projectRoot -ChangedPath (Join-Path $projectRoot 'GameData' 'Logic' 'user' 'root.xml') -SkipXrsCompilation

        $result.ExitCode | Should -Be 0
        ($result.Output -join "`n") | Should -Match 'STATUS=success'
        ($result.Output -join "`n") | Should -Not -Match "Local include 'missing\.xml'"
    }

    It 'fails when an FT include references an unsupported file type' {
        $projectRoot = Join-Path $TestDrive 'unsupported-include-project'
        Initialize-XrProjectFixture -ProjectRoot $projectRoot -RootXmlContent '<ft><include name="notes.txt" /></ft>'

        $result = Invoke-XrValidatorCli -ProjectRoot $projectRoot -ChangedPath (Join-Path $projectRoot 'GameData' 'Logic' 'user' 'root.xml') -SkipXrsCompilation

        $result.ExitCode | Should -Be 1
        ($result.Output -join "`n") | Should -Match 'STATUS=failed'
        ($result.Output -join "`n") | Should -Match "Local include 'notes\.txt' must reference a \.xml or \.xrs file\."
    }

    It 'fails when currentRunCfg resolves to multiple runcfg entries' {
        $projectRoot = Join-Path $TestDrive 'duplicate-runcfg-project'
        Initialize-XrProjectFixture -ProjectRoot $projectRoot -RootXmlContent '<ft />'
        Set-Content -LiteralPath (Join-Path $projectRoot 'project.mwprj') -Value '<project currentRunCfg="desktop"><runcfg name="desktop" engineConfig="./config.xml" /><runcfg name="desktop" engineConfig="./config.xml" /></project>' -Encoding utf8

        $result = Invoke-XrValidatorCli -ProjectRoot $projectRoot -AllProjectFiles -SkipXrsCompilation

        $result.ExitCode | Should -Be 1
        ($result.Output -join "`n") | Should -Match 'STATUS=failed'
        ($result.Output -join "`n") | Should -Match "currentRunCfg 'desktop' resolves to multiple runcfg entries"
    }

    It 'matches currentRunCfg against runcfg names using platform-aware casing rules' {
        $projectRoot = Join-Path $TestDrive 'runcfg-case-match-project'
        Initialize-XrProjectFixture -ProjectRoot $projectRoot -RootXmlContent '<ft />'
        Set-Content -LiteralPath (Join-Path $projectRoot 'project.mwprj') -Value '<project currentRunCfg="DESKTOP"><runcfg name="desktop" engineConfig="./config.xml" /></project>' -Encoding utf8

        $result = Invoke-XrValidatorCli -ProjectRoot $projectRoot -AllProjectFiles -SkipXrsCompilation

        if ($IsWindows) {
            $result.ExitCode | Should -Be 0
            ($result.Output -join "`n") | Should -Match 'STATUS=success'
        }
        else {
            $result.ExitCode | Should -Be 1
            ($result.Output -join "`n") | Should -Match 'STATUS=failed'
            ($result.Output -join "`n") | Should -Match "currentRunCfg 'DESKTOP' does not resolve to a runcfg entry"
        }
    }

    It 'accepts a project whose active run configuration uses a non-default engine config file' {
        $projectRoot = Join-Path $TestDrive 'alternate-engine-config-project'
        Initialize-XrProjectFixture -ProjectRoot $projectRoot -RootXmlContent '<ft />'
        Remove-Item -LiteralPath (Join-Path $projectRoot 'config.xml') -Force
        Set-Content -LiteralPath (Join-Path $projectRoot 'project.mwprj') -Value '<project currentRunCfg="desktop"><runcfg name="desktop" engineConfig="./config_ut.xml" /></project>' -Encoding utf8
        Set-Content -LiteralPath (Join-Path $projectRoot 'config_ut.xml') -Value '<config version="1.0"><struct name="Scene"><item name="logic" value="./GameData/Logic/user/root.xml" /></struct><struct name="Graphics"><item name="renderSetupFilePath" value="./GameData/renderSetup.xml" /></struct></config>' -Encoding utf8

        $result = Invoke-XrValidatorCli -ProjectRoot $projectRoot -AllProjectFiles -SkipXrsCompilation

        $result.ExitCode | Should -Be 0
        ($result.Output -join "`n") | Should -Match 'STATUS=success'
    }

    It 'marks XRS validation failed when the runtime compiler rejects a script' {
        $projectRoot = Join-Path $TestDrive 'xrs-compile-error-project'
        $bundleRoot = Join-Path $TestDrive 'xr-bundle'
        $compilerPath = Join-Path $bundleRoot 'Runtime' 'XR_1.2.3.4' 'Apps' 'xrviewer' 'FTSceneManager.dll'

        Initialize-XrProjectFixture -ProjectRoot $projectRoot -RootXmlContent '<ft />' -AdditionalFiles @{
            'GameData/Logic/user/failing.xrs' = 'FAIL'
        }
        New-TestXrsCompilerAssembly -AssemblyPath $compilerPath

        $result = Invoke-XrValidatorCli -ProjectRoot $projectRoot -AllProjectFiles -XrBundleRoot $bundleRoot

        $result.ExitCode | Should -Be 1
        ($result.Output -join "`n") | Should -Match 'STATUS=failed'
        ($result.Output -join "`n") | Should -Match 'XRS_VALIDATION=failed'
        ($result.Output -join "`n") | Should -Match 'XRS compile error: .*synthetic compile failure'
    }

    It 'detects when a project path does not match the on-disk file name casing exactly' {
        $projectRoot = Join-Path $TestDrive 'case-mismatch-project'
        $reportPath = Join-Path $TestDrive 'case-mismatch-report.json'

        Initialize-XrProjectFixture -ProjectRoot $projectRoot -RootXmlContent '<ft />' -AdditionalFiles @{
            'GameData/Logic/user/shared.xml' = '<ft />'
        }

        $validatorResult = Invoke-XrValidatorCli -ProjectRoot $projectRoot -ChangedPath (Join-Path $projectRoot 'GameData' 'Logic' 'user' 'root.xml') -SkipXrsCompilation -ReportPath $reportPath
        $tokens = $null
        $parseErrors = $null
        $validatorAst = [System.Management.Automation.Language.Parser]::ParseFile($script:ValidatorPath, [ref]$tokens, [ref]$parseErrors)
        $caseCheckFunction = $validatorAst.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Test-ExactCasePath' }, $true)

        if ($null -eq $caseCheckFunction) {
            throw 'Test-ExactCasePath was not found in Validate-XrProject.ps1.'
        }

        . ([scriptblock]::Create($caseCheckFunction.Extent.Text))
        $caseMatch = Test-ExactCasePath -Path (Join-Path $projectRoot 'GameData' 'Logic' 'user' 'Shared.xml') -Root (Join-Path $projectRoot 'GameData' 'Logic')
        $siblingMatch = Test-ExactCasePath -Path (Join-Path $projectRoot 'GameData' 'LogicElse' 'user' 'root.xml') -Root (Join-Path $projectRoot 'GameData' 'Logic')

        $validatorResult.ExitCode | Should -Be 0
        $caseMatch | Should -BeFalse
        $siblingMatch | Should -BeFalse
        (Get-Content -Raw -LiteralPath $reportPath | ConvertFrom-Json).status | Should -Be 'success'
    }
}
