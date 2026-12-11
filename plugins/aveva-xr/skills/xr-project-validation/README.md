# xr-project-validation skill

This skill provides static validation of XR Studio project XML, project descriptors, and XRS scripts against the installed XR Framework.

## Contents

- `SKILL.md`: usage, parameters, result contract, and the XR Framework prerequisite.
- `scripts/Validate-XrProject.ps1`: validates project files and compiles XRS content when the exact Framework's compiler is available.

## Scope

This skill is specific to the `xr-expert` agent's job of validating the XR project files it produces. It is not a general-purpose XML validator: it assumes the FT XML/XRS/`.mwprj`/`.manifest` domain conventions documented in the `xr-knowledge` skill, and its XRS compilation step is inert without a locally installed XR Framework Bundle.
