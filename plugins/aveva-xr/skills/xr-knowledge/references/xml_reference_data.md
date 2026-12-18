# FT XML reference data

Use the bundled JSON snapshots for exact lookups. Use
[xml_grammar.md](xml_grammar.md) for parser semantics and dynamic exceptions;
the data files alone are not a runtime schema.

## Snapshot provenance

| Artifact | Contents | Source snapshot | SHA-256 |
|---|---|---|---|
| [xml_ft_language_model.json](xml_ft_language_model.json) | FT parser constructs, field types, targets, command keywords, and coroutine-only keywords | `XR_VSCodeExtension/server/src/xml/ftXmlLanguageModel.json`; framework release `5.3.0`, line `5.3.x`, framework revision `a0026903ec6745e10d0f32c35d4a91a187f747e3`, verified `2026-08-21` | `1C7AD5777A9CE0C6C96F32110EFA48E27D853711448CD74E7B4D4CF01C45B025` |
| [xml_node_types.json](xml_node_types.json) | Runtime node names, direct fields, inheritance, enums, field access, runtime creation, target restrictions, and plugin restrictions | `XR_VSCodeExtension/server/src/data/nodeTypes.json`; model version `5.3.0`, extension revision `bf291f718d755b3e91fa473f6027b2ced3cb9277` | `0D0BDFB38FB8EF3C56581D3A539881746C2C42FA55BCAB439CD75A350EBD9119` |

The language model's `sourceRevision` exactly matches the inspected
`XR_Framework` revision. The node catalog was verified by the extension against
that framework node factory. This does not make either artifact valid for a
different framework line.

## Data shapes

### FT language model

The top-level members are:

- `schemaVersion`
- `sourceFrameworkRelease`
- `supportedFrameworkLine`
- `sourceRevision`
- `lastVerifiedAt`
- `targets`
- `fieldTypes`
- `elements`
- `commandStatements`
- `coroutineOnlyStatements`

Each `elements` entry describes a parser construct. A field may provide
`name`, `type`, `use`, `default`, `description`, and `enumValues`.
`allowUnknownAttributes: true` means attributes are resolved dynamically; it
does not mean arbitrary attributes are safe.

### Node catalog

The top-level members are:

- `version`
- `description`
- `nodeTypes`
- `availability`

Each `nodeTypes` entry may provide:

- `category`
- `description`
- `inherits`
- `canCreateAtRuntime`
- `fields`

Each field may provide:

- `name`
- `type`
- `use`
- `default`
- `description`
- `enumValues`
- `access`
- `targets`
- `plugins`

The separate `availability` object applies node-level target or plugin
restrictions.

## Required lookup algorithm

### Parser construct

1. Look for the exact element name in `xml_ft_language_model.json.elements`.
2. Preserve its documented case. Parser constructs are case-sensitive, except
   that runtime source explicitly accepts both `module` and `Module`.
3. Apply mandatory fields and enum values.
4. If `allowUnknownAttributes` is true, use the dynamic rule in
   [xml_grammar.md](xml_grammar.md); never invent attributes.

### Runtime node

1. Uppercase only the first character of the authored tag and preserve the
   remainder. For example, `camera` maps to `Camera`, but `CAMERA` does not.
2. Find the resulting key in `xml_node_types.json.nodeTypes`.
3. Reject an absent node unless the exact target bundle exposes a verified
   plugin node with that name.
4. Follow `inherits` recursively to `NodeBase`.
5. Merge fields base-to-derived. A derived field with the same name overrides
   its inherited field.
6. Exclude fields whose `access` is `read-only` or `event` when authoring
   attributes.
7. Enforce every `use: "mandatory"` field and exact `enumValues`.
8. Check field-level and node-level availability for the selected target and
   enabled plugins.
9. Check `canCreateAtRuntime` before using the type in a dynamic
   `<createnode>`.

Do not load the complete node catalog into context when a targeted object
lookup is sufficient.

## Availability semantics

Modeled concrete targets are:

- `neko`
- `nx-windows`
- `wasm`
- `android`
- `ios`

An absent availability entry means no restriction is modeled. A target entry
of `nx` is a legacy aggregate for `nx-windows`, `wasm`, `android`, and `ios`;
it excludes `neko`.

When `plugins` contains multiple names, at least one named plugin must be
enabled. A plugin name in the catalog is an availability requirement, not
proof that the current project includes the plugin.

Examples:

- `availability.Group.targets` is `["neko"]`; `Group` is not a portable
  cross-target container.
- `availability.ARKitManager.targets` is `["nx"]`; it is excluded from Neko.
- `availability.BrowserClient.plugins` is `["webView2", "cefBrowser"]`; one of
  those exact plugins must be available.

## Dynamic constructs

Static lookup is insufficient for:

- `ScriptObject`: `class` is mandatory. Additional attributes come from public
  fields of the exact included XRS class.
- `Module`: `moduleType` selects
  `GameData/Modules/<moduleType>/manifest.xml`. Configuration, input, and
  output attributes come from that manifest.
- `patch`: attributes other than `name` and `postLink` must be writable fields
  on the named existing node.
- `Command` and `Coroutine`: child elements are command DSL statements, not
  runtime nodes. Their exact grammar is in
  [xml_grammar.md](xml_grammar.md).
- Plugin nodes: fields and platform support come from the exact plugin
  implementation and bundle.

## Verified catalog invariants

These values make accidental truncation or drift detectable:

- model version: `5.3.0`
- node type entries: `208`
- direct field entries: `1923`
- mandatory direct fields: `69`
- fields with enum values: `135`
- node-level availability entries: `82`
- missing inheritance parents: `0`

Base entries such as `NodeBase` and `ScriptClass` are inheritance metadata and
have `canCreateAtRuntime: false`; they are not tags to instantiate.

## Known model and editor gaps

Runtime source is the tie-breaker for these known discrepancies:

- `define` reads `variable` first and falls back to `name`; `variable` wins
  when both exist, although the language model marks `name` mandatory.
- `stream.direction` is mandatory at runtime, although the language model
  marks it optional.
- `plugin` is represented in the language model but is compiled out for NX
  runtime builds.
- `matrixinit` is parseable as a command keyword but has no runtime
  implementation. Do not emit it.
- The editor performs case-insensitive model lookup. Runtime parser constructs
  and attributes are case-sensitive, and runtime node lookup only normalizes
  the first character.
- Outside `Command` and `Coroutine`, child completion is permissive and does
  not prove that a node is legal under the current parent.
- Command statements allow dynamic attributes in the editor, so diagnostics
  cannot validate their full attribute grammar.
- Editor semantic diagnostics cover unknown elements and attributes, mandatory
  attributes, target availability, and literal enum values only for a supported
  5.3.x project with a concrete target.
- Dynamic enum expressions beginning with `@`, `[`, `%`, or `#` bypass editor
  enum checking.
- The editor value lexer recognizes only a subset of the runtime resolver
  language. Use [xml_grammar.md](xml_grammar.md), not editor coloring or
  completion, as the resolver contract.
- Automatic target detection does not cover Android or iOS.

## Maintenance source map

When refreshing these snapshots, inspect the version-matched equivalents of:

- `XR_Framework/code/shared/shared.scenemanager.scene/FTParser.cs`
- `XR_Framework/code/shared/shared.scenemanager.scene/FTRoute.cs`
- `XR_Framework/code/shared/shared.scenemanager.nodes/commons/FTNodeFactory.cs`
- `XR_Framework/code/shared/shared.scenemanager.nodes/script/FTCommand.cs`
- `XR_Framework/code/shared/shared.scenemanager.nodes/script/Coroutine.cs`
- `XR_Framework/code/shared/shared.commons/lang/StringResolver.cs`
- `XR_Framework/code/shared/shared.commons/types/FTNode.cs`
- `XR_Framework/code/shared/shared.xrs/nodes/ScriptObject.cs`
- `XR_Framework/code/shared/shared.xrs/nodes/XrsManager.cs`
- `XR_VSCodeExtension/server/src/xml/ftXmlLanguageModel.json`
- `XR_VSCodeExtension/server/src/data/nodeTypes.json`
- `XR_VSCodeExtension/server/src/data/nodeTypes.ts`
- `XR_VSCodeExtension/server/src/xml/ftXmlDiagnostics.ts`

Refresh both JSON artifacts together, update the provenance and invariants,
then re-check every discrepancy above. Do not infer a new framework version
from a file timestamp.
