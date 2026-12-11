# FT XML scene and logic authoring

FT XML is the XR runtime's scene and logic language with an exact lowercase
`<ft>` root. This guide is the practical authoring workflow for the source-
aligned XR Framework 5.3.x snapshot.

For exact syntax use [xml_grammar.md](xml_grammar.md). For exact node, field,
enum, target, and plugin lookups use
[xml_reference_data.md](xml_reference_data.md).

## 1. Identify the XML family first

XR projects contain several unrelated XML languages:

| File or root | Family | Use |
|---|---|---|
| `<ft>` | FT scene and logic | Nodes, defines, includes, routes, commands, graphic contexts, and XRS integration |
| `<config>` | Engine configuration | Runtime configuration keys and paths |
| `project.mwprj` / `<project>` | XR Studio project | Run configurations and IDE file sections |
| `project.manifest` / `<Project>` | Project manifest | Framework version and content dependencies |
| `<renderSetup>` | Render setup | Viewports and render layers |
| `<dictionary>` | Localization | Language dictionary data |
| `<Version>` | Runtime project version | Version metadata |
| `.mwx` / `<mwx>` | Model format | Model scene data |
| `.shd` / `<genshader>` | Shader library | Generated shader definitions |

Do not apply FT elements or the FT node catalog to another family. See
[xr_project.md](xr_project.md) for project-level relationships and template
selection.

## 2. Required authoring sequence

1. Read [xr_bundles.md](xr_bundles.md).
2. Read `project.manifest` and record the child
   `Framework.currentVersion`.
3. Resolve the active `project.mwprj` run configuration and concrete target.
4. Confirm that the exact runtime and package bundle exist.
5. Classify the XML file by root and role.
6. For FT XML, select parser constructs from
   [xml_ft_language_model.json](xml_ft_language_model.json).
7. Resolve each runtime node and all inherited writable fields in
   [xml_node_types.json](xml_node_types.json).
8. Check target, plugin, module-manifest, and XRS-reflection requirements.
9. Validate well-formedness, editor diagnostics, includes, and cross-file
   references.
10. Launch with the exact target runtime.

If the project targets a framework other than 5.3.x, use the matching bundle
and templates as the source of truth. Treat this snapshot only as comparison
data.

## 3. FT document shape

```xml
<?xml version="1.0" encoding="utf-8"?>
<ft type="script" version="1">
</ft>
```

The root must be exactly `ft`. The `type` and `version` values above are common
5.3.x template conventions; the parser does not generally enforce the root
version.

An FT file can be a main logic file, an included fragment, a script setup, a
graphic context, or a module/template definition. Its filename and directory
are project conventions, not sufficient evidence of its grammar.

Only runtime context types may be root-level runtime nodes. A `ScriptObject`,
`Command`, or other non-context runtime node directly under `<ft>` causes a
runtime parser error. Use the context supplied by the version-matched template.
If that context is unknown, emit only a labeled fragment for insertion under an
existing verified context.

### Node placement between `graphiccontext` and `script` files

`.mwprj` records each FT file's role through its `type` attribute; see
[xr_project.md](xr_project.md) for the full type list. A graphic context is
typically split into a `type="graphiccontext"` file (for example
`graphic_context.xml`) that includes a paired `type="script"` file (for
example `graphic_context_logic.xml`).

- Declare and configure visual, editable nodes — any node meant to appear and
  be edited in XR Studio's node panel, such as cameras, shapes, textures,
  panels, and buttons — in the `type="graphiccontext"` file.
- Reserve the `type="script"` file for logic: `Command`/`Coroutine`
  definitions, `route` wiring, `<include>` of `.xrs` files, and `ScriptObject`
  instantiations.
- `ScriptObject` is the one exception to the node-placement guidance above.
  Even though it looks like a node declaration, it does not correspond to an
  editable node in XR Studio's node panel; it only wraps XRS scripting for
  XML routing. Declare it in the `type="script"` file alongside the logic it
  wires, not in the `type="graphiccontext"` file.
- This is a strong convention for keeping the node panel and script logic
  cleanly separated, not a runtime requirement: the FT parser does not
  validate the `type` attribute (see [xml_grammar.md](xml_grammar.md)), and a
  node declared in a `type="script"` file still works. Follow it by default;
  deviate when the user asks for a different placement or a specific
  situation gives a concrete advantage.

### Node grouping within `graphiccontext` files

Within a `type="graphiccontext"` file, node declarations sit inside nested
`<group>` elements, and each `<group>` holds only nodes of one node type: for
example a `<group name="Camera">` containing only `Camera` nodes, a
`<group name="Mesh">` containing only `Mesh` nodes, and so on. Follow this
convention when adding a node:

- Add the new node inside the existing `<group>` for its type when that group
  already exists.
- Create a new `<group>` named for the node's type when no matching group
  exists yet, rather than mixing node types inside an existing group.
- `type="script"` files, including the paired logic file, rarely use `<group>`
  this way. Grouping there is optional and, when used, is only for
  code-organization or sorting purposes, not a required convention.

## 4. Source-backed core patterns

The identifiers in the following snippets are shape-only examples. Replace and
verify every identifier against the current project.

### Define

```xml
<define name="FEATURE_ENABLED" type="sbool" value="true" />
```

Use `name` for new content. The runtime reads `variable` first and falls back
to `name`, so `variable` wins when both attributes exist. `overwrite` and
`resolve` are optional booleans. Use only the types and structured forms listed
in [xml_grammar.md](xml_grammar.md).

### Include

```xml
<include name="FEATURE/FEATURE_LOGIC.xml" />
<include name="FEATURE/FEATURE_LOGIC.xrs" />
```

Includes support `.xml` and `.xrs`. Paths resolve from the runtime logic path,
normally `GameData/Logic`. `mandatory` defaults to `true`; include cycles fail.
Verify path casing on a case-sensitive filesystem.

### XRS class instance

```xml
<ScriptObject name="SCRIPT_OBJECT" class="NAMESPACE::CLASS" />
```

The XRS file must be included before the class is instantiated. `class` is
mandatory. Any additional XML attribute must match a public field on that
exact XRS class; private fields and plausible-looking names are invalid. Place
the `ScriptObject` under the verified context that owns it.

### Route

```xml
<route
    from="SOURCE_NODE.SOURCE_FIELD"
    to="TARGET_NODE.TARGET_FIELD_OR_METHOD" />
```

The uppercase names are explicit placeholders. Before replacing them:

- verify that both nodes exist when the linking pass runs;
- verify the source field or event;
- verify the writable target field or callable method;
- verify value type compatibility;
- use `value`, `condition`, and `resolve` only when their runtime semantics are
  required.

Do not create a route with guessed endpoints.

### Command calling XRS

```xml
<Command name="COMMAND_NAME">
    <execute script="SCRIPT_OBJECT.PUBLIC_METHOD" />
</Command>
```

The `script` target and named parameters must match the included public XRS
method. Use the command table in [xml_grammar.md](xml_grammar.md) for all child
statements. Child statement names are lowercase and are not ordinary nodes.
Place the `Command` under a verified context.

## 5. Runtime node workflow

For every non-parser element:

1. Normalize only the first character to uppercase.
2. Look up the exact type in `xml_node_types.json.nodeTypes`.
3. Follow `inherits` to `NodeBase`.
4. Merge fields base-to-derived.
5. Emit only fields that are not `read-only` or `event`.
6. Include mandatory fields.
7. Preserve exact attribute and enum casing.
8. Check field-level and node-level target restrictions.
9. Check required plugins.
10. Confirm the parent/context relationship from a matching template or
    runtime source.

Do not use `Group` as a generic portable container: the bundled 5.3.0
availability model restricts it to Neko.

## 6. Dynamic constructs

### Module

`Module` and `module` are both recognized, but use the casing found in the
version-matched template. `moduleType` is mandatory. Read
`GameData/Modules/<moduleType>/manifest.xml` to obtain valid configuration,
input, and output attributes. A PAK name or module list from another project is
not reusable evidence.

### patch

`patch.name` identifies an existing node. Additional attributes are writable
fields on that node, including dynamic ScriptObject or Module fields where
applicable. Use `postLink` only when the field must be reapplied after links are
resolved.

### Command and Coroutine

Their body is a separate statement DSL. Use
[xml_grammar.md](xml_grammar.md) for statement attributes, block structure,
value resolution, and coroutine restrictions. In particular:

- statement tags are lowercase;
- `wait`, `goto`, and `label` belong at coroutine top level;
- `matrixinit` must not be emitted;
- dynamic create-node and create-route values need the complete `[R...]` form
  when runtime resolution is intended.

### Plugin nodes

Plugin loading and fallback are target-specific. Plugin loading is unavailable
on NX in the inspected runtime, and unknown-node plugin fallback is a desktop
path. Inspect the exact plugin implementation and bundle before authoring a
plugin node.

## 7. Values and expressions

FT values have separate parse-time substitutions, runtime references,
condition/ternary forms, math forms, string formatting, and raw field import.
They are not interchangeable.

Before emitting an expression:

1. identify when it must resolve;
2. select the exact syntax from the value grammar in
   [xml_grammar.md](xml_grammar.md);
3. check whether the receiving field stores the string verbatim or invokes the
   resolver later;
4. avoid mixed `^` and `+` condition operators;
5. avoid commas or colons inside ternary, switch, or format branches;
6. use `[R...]` only for the documented repeated/custom-resolution cases.

Editor highlighting recognizes only a subset of the runtime resolver language.

## 8. XML and XRS integration checklist

- The `.xrs` include path exists with exact casing.
- The XRS namespace and class exist.
- `ScriptObject.class` uses `Namespace::Class`.
- Additional ScriptObject attributes match public XRS fields and types.
- `execute script` names a public synchronous method.
- Named XML command arguments match the callee's declared arguments.
- Route targets that invoke XRS resolve to the intended ScriptObject method.
- XRS runtime API calls are valid according to
  [xrs_runtime_api.md](xrs_runtime_api.md).

## 9. Validation ladder

1. Parse as well-formed XML.
2. Confirm the root matches the intended XML family.
3. Validate parser constructs against `xml_ft_language_model.json`.
4. Validate runtime nodes, inheritance, fields, enums, access, and availability
   against `xml_node_types.json`.
5. Apply every dynamic exception.
6. Resolve all include, route, node, module, plugin, and XRS references.
7. Use XR Studio or the VS Code extension for early diagnostics.
8. Inspect `engineering.log` for editor-hosted execution and project
   `engine.log` for runtime execution when applicable.
9. Launch the exact `Framework.currentVersion` with the selected target.

Editor completion or a clean XML parse does not prove runtime compatibility.
