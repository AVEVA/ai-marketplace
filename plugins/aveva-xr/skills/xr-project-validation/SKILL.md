---
name: xr-project-validation
description: This skill statically validates an XR Studio project's XML descriptors and XRS scripts against the exact installed XR Framework, for use after an XR Expert agent creates or modifies XR project files and needs to verify the result before reporting completion.
maintainer: niccolo.mangiarotti@aveva.com
metadata:
  personas: "developer, qa-test"
  topics: "XR, validation"
---

# XR Project Validation

This skill owns the deterministic mechanics of static XR project validation. It does not decide when validation must run, how to interpret results for a user, or how to repair a failed project — those decisions belong to the consuming agent.

## Script

- [Validate-XrProject.ps1](scripts/Validate-XrProject.ps1): validates `project.manifest`, `project.mwprj`, `config.xml`, and the XML/XRS files they reference or include, then compiles XRS content with the deployed Framework's `FTSceneManager.dll` when available.

## Usage

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File "<skill-root>/scripts/Validate-XrProject.ps1" -ProjectRoot "<project root>" -ChangedPath "<changed file or directory 1>","<changed file or directory 2>"
```

Parameters:

- `-ProjectRoot` (required): the XR project's root directory.
- `-ChangedPath`: one or more files or directories to validate, each resolved relative to the caller's current PowerShell location when not rooted. Pass multiple paths as comma-separated values or as a PowerShell array; do not repeat the named parameter.
- `-AllProjectFiles`: validate every `.xml`/`.xrs` file under `-ProjectRoot` instead of `-ChangedPath`. Required when no project files changed but the user explicitly asks to validate the whole project.
- `-XrBundleRoot`: overrides automatic discovery of the installed XR Framework Bundle root (see XR Framework Prerequisite below).
- `-SkipXrsCompilation`: skips XRS compilation and reports `xrsValidation=skipped`; when XRS files are in scope, the overall status is `inconclusive` because compilation did not run.
- `-ReportPath`: writes the full JSON result to this path in addition to the terminal output.

The script always validates XML structure, local `<include>` resolution, and include-cycle detection regardless of Framework availability. Terminal output includes a `STATUS=<success|failed|inconclusive>` line, summary counters, and one `ERROR=`/`WARNING=` line per finding.

## XR Framework Prerequisite

XRS compilation requires the exact Framework runtime version declared in the project's `project.manifest` (`<Framework currentVersion="...">`) to be installed locally, specifically its deployed `FTSceneManager.dll` under `<bundle root>/Runtime/XR_<version>/Apps/xrviewer/`.

The script discovers the bundle root automatically, in order: an explicit `-XrBundleRoot`, the `XR_BUNDLE_ROOT` environment variable, `C:\AVEVA\XR\Bundle` on Windows, then `AVEVA\XR\Bundle` at the root of every local filesystem drive.

When no bundle exposes the exact Framework version's `FTSceneManager.dll`, the script still completes every other check and reports `STATUS=inconclusive` with a warning identifying the missing compiler; it does not fail validation solely for this reason.

## Result Contract

- `STATUS=failed`: at least one validation error was found. The project is not correct as-is.
- `STATUS=inconclusive`: every check that could run passed, but at least one required static check remained unverifiable. This occurs when XRS compilation was skipped or could not run because the exact Framework's `FTSceneManager.dll` was unavailable, or when a local XML `<include>` uses runtime-expression syntax that cannot be statically resolved.
- `STATUS=success`: every check ran and passed, including XRS compilation when XRS files were in scope.

A static pass proves XML and XRS compilation checks only; it does not prove interactive or visual runtime behavior.
