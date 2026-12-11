# AVEVA XR

XR project engineering with canonical domain knowledge, static validation, and optional documentation caching.

## Agent

| Agent | Purpose |
|-------|---------|
| [AVEVA's XR Expert Agent](agents/xr-expert.agent.md) | Creates, modifies, validates, and troubleshoots XR projects, XML scenes, and XRS scripts. |

## Skill

| Skill | Purpose |
|-------|---------|
| [xr-knowledge](skills/xr-knowledge/SKILL.md) | Provides canonical XR terminology, architecture, workflow, runtime API, grammar, project, and XML scene references. |
| [xr-documentation-caching](skills/xr-documentation-caching/SKILL.md) | Builds, updates, verifies, and inspects shared local official XR Documentation cache artifacts. |
| [xr-project-validation](skills/xr-project-validation/SKILL.md) | Statically validates XR project XML, project descriptors, and XRS scripts against the installed XR Framework. |

## Prerequisites

- PowerShell 7 or later for validation and optional cache scripts.
- The [matching XR Framework Bundle](skills/xr-project-validation/SKILL.md#xr-framework-prerequisite)
  for XRS compilation, and XR Studio or XRViewer for runtime verification.

## Structure

```text
plugins/aveva-xr/
├── .claude-plugin/plugin.json
├── .github/plugin/plugin.json
├── agents/
│   └── xr-expert.agent.md
├── README.md
└── skills/
    ├── xr-documentation-caching/
    │   └── scripts/
    ├── xr-knowledge/
    │   └── references/
    └── xr-project-validation/
        └── scripts/
```

