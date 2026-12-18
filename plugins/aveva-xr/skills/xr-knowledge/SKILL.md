---
name: xr-knowledge
description: This skill provides canonical AVEVA XR knowledge for creating, editing, reviewing, validating, or troubleshooting XR Studio projects, FT XML scene and logic files, XRS scripts, manifests, configurations, bundles, modules, and runtime API usage when a task mentions XR Studio, XR projects, .mwprj, project.manifest, <ft> XML, graphic contexts, nodes, routes, defines, includes, XRS, XRViewer, or XR modules.
maintainer: niccolo.mangiarotti@aveva.com
metadata:
  personas: "developer"
  topics: "XR, implementation"
---

# XR Knowledge

Use this skill to ground XR work in versioned, source-backed knowledge instead
of guessing proprietary XML elements, node fields, XRS syntax, or project
layout.

## Reference routing

Read [references/xr_bundles.md](references/xr_bundles.md) first. Then load only
the references required for the task:

| Task | Read |
|---|---|
| Create or repair an XR Studio project | [references/xr_project.md](references/xr_project.md) |
| Understand the development, build, and deployment lifecycle | [references/xr_workflow.md](references/xr_workflow.md) |
| Author FT XML with a `<ft>` root | [references/xml_scene.md](references/xml_scene.md), then [references/xml_grammar.md](references/xml_grammar.md) |
| Look up an exact FT element, node, field, enum, target, or plugin restriction | [references/xml_reference_data.md](references/xml_reference_data.md), then query [references/xml_ft_language_model.json](references/xml_ft_language_model.json) and [references/xml_node_types.json](references/xml_node_types.json) |
| Author or review XRS | [references/xrs_reference_data.md](references/xrs_reference_data.md), then [references/xrs_grammar.md](references/xrs_grammar.md), [references/xrs_info.md](references/xrs_info.md), and [references/xrs_runtime_api.md](references/xrs_runtime_api.md) |
| Connect FT XML and XRS | Load both XML references and all relevant XRS references |
| Maintain or reconcile XRS knowledge | [references/xrs_reference_data.md](references/xrs_reference_data.md) |

## Required authoring workflow

1. You MUST read [references/xr_bundles.md](references/xr_bundles.md) first.
2. You MUST determine the project's child `Framework.currentVersion`, selected
   run configuration, runtime target, and installed bundle before selecting
   syntax, modules, templates, or an executable. For a new project, obtain the
   framework version and target from the user or the selected XR Studio
   template.
3. You MUST identify the XML family before editing it. FT `<ft>`, engine
   `<config>`, `project.mwprj`, `project.manifest`, and `<renderSetup>` are
   different formats; FT rules MUST NOT be applied to every XML file.
4. For an FT runtime node, normalize only its first character to uppercase for
   catalog lookup (`camera` becomes `Camera`) while preserving the rest of the
   name. Parser constructs use their documented casing.
5. You MUST follow the node's inheritance chain and check mandatory fields,
   field access, enum values, runtime target, and plugin availability before
   emitting it. Every non-context runtime node MUST be placed under a verified
   FT context. If the context is unknown, emit a labeled fragment and required
   insertion point rather than inventing a context or placing the node directly
   under `<ft>`. You MUST NOT invent an attribute because it looks plausible.
6. You MUST apply the documented dynamic rules for `ScriptObject`, `Module`,
   `patch`, `Command`, and `Coroutine`; the static node catalog is not
   sufficient for those constructs.
7. When XML includes or instantiates XRS, you MUST validate both sides:
   include path, namespace and class, public fields exposed as XML attributes,
   and invoked method names and arguments.
8. You MUST create runnable projects from the template matching the selected
   framework and target. Preserve its configuration, render setup, assets, and
   build dependencies; there is no universal minimal XR project template.
9. You MUST validate XML well-formedness and use XR Studio or VS Code
   diagnostics as early feedback, but only a launch with the exact target
   runtime is final compatibility evidence.

## Evidence and version policy

- Exact installed bundle sources and matching templates take precedence.
- Official AVEVA XR documentation is authoritative for the version it
  documents.
- `xml_ft_language_model.json` is a source-aligned XR 5.3.x FT meta-language
  snapshot.
- `xml_node_types.json` is a 5.3.0-derived editor completion snapshot, not a
  complete runtime schema. Its provenance and known gaps are documented in
  `xml_reference_data.md`.
- The XRS grammar, runtime API, and patterns are source-aligned to XR Framework
  5.3.x revision `a0026903ec6745e10d0f32c35d4a91a187f747e3`. Their evidence
  hierarchy and known limits are documented in `xrs_reference_data.md`.
- Examples demonstrate patterns, not universal filenames, modules, project
  layouts, or run configurations.
- If sources disagree, you MUST report the discrepancy and ask which framework
  version and target apply instead of silently choosing.

## Output expectations

- Keep XR terminology consistent with the references files.
- Distinguish verified facts, version-specific facts, and assumptions.
- Cite the reference file supporting each major claim.
- State which validations were performed and which still require XR Studio or
  the target runtime.

## Constraints

- You MUST NOT invent XR elements, node types, fields, enum values, module
  configuration names, project attributes, or XRS APIs.
- You MUST NOT infer XRS syntax or APIs from C#. XRS member names and types are
  case-sensitive, structured methods may mutate instead of return, and only
  runtime-registered or source-verified calls may be emitted.
- If a requested route lacks concrete source and destination endpoints, you
  MUST ask for them or emit explicit placeholders; you MUST NOT choose
  plausible-looking node or field names.
- You MUST NOT treat editor acceptance as proof of runtime validity: current
  FT diagnostics are intentionally incomplete.
- Treat official AVEVA XR Documentation under
  `https://docs.aveva.com/bundle/xr` or
  `https://docs.aveva.com/bundle/xr-studio` as authoritative XR sources.
- Treat non-AVEVA web content as supplementary only unless the user explicitly
  requests it.
- Prefer concise, evidence-based guidance over speculation.
