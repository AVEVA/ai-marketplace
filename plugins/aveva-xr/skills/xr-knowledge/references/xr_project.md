# XR Studio project structure

XR Studio projects are versioned, target-specific bundles of project metadata,
engine configuration, render setup, FT XML, XRS, modules, and assets. Create a
project from the template matching its framework and target; do not synthesize
a universal minimal project from this reference.

Read [xr_bundles.md](xr_bundles.md) before selecting a template or runtime.
Use [xml_scene.md](xml_scene.md) and
[xml_grammar.md](xml_grammar.md) only for files with an exact `<ft>` root.

## 1. Source-of-truth order

For an existing project:

1. `project.manifest` child `Framework.currentVersion`
2. selected `project.mwprj` run configuration
3. exact installed `Runtime/XR_<Framework.currentVersion>`
4. exact installed `Package/Core_<Framework.currentVersion>`
5. matching project and item templates, module manifests, and plugin metadata
6. official documentation for that framework version
7. the bundled 5.3.x knowledge snapshot, only when versions match

For a new project, the selected XR Studio template establishes this contract.
If version or target is unknown, obtain it before creating files.

## 2. Project dependency flow

```text
project.manifest
  -> Framework.currentVersion and content dependencies

project.mwprj
  -> selected runcfg
  -> executable and engineConfig

engineConfig (<config>)
  -> Scene.logic
  -> Graphics.renderSetupFilePath
  -> optional additional configuration

Scene.logic (<ft>)
  -> XML and XRS includes
  -> contexts, nodes, modules, routes, commands

renderSetupFilePath (<renderSetup>)
  -> viewports and target-specific render layers
```

Preserve every link created by the template. A project that has FT logic but
loses its configuration, render setup, assets, module PAKs, or build commands
is not a runnable equivalent.

## 3. XML families in a project

| Artifact | Exact root | Authority |
|---|---|---|
| FT scene and logic XML | `<ft>` | FT parser, bundled FT language model, node catalog |
| Engine configuration | `<config>` | Version-matched config template and configuration loader |
| XR Studio project | `<project>` | Version-matched `.mwprj` template and project parser |
| Project manifest | `<Project>` | Version-matched template and manifest parser |
| Render setup | `<renderSetup>` | Version-matched render template and render parser |
| Localization | `<dictionary>` | Version-matched dictionary template/parser |
| Version metadata | `<Version>` | Version file parser |
| Model data | `<mwx>` | Model exporter/parser |
| Shader library | `<genshader>` | Shader generator/parser |

Other tooling-specific XML roots also exist. Never infer a grammar from the
`.xml` extension alone.

## 4. Creating a project safely

1. Select the framework version and runtime target.
2. Locate `Package/Core_<version>/ProjectTemplates` in the installed bundle or
   create the project through the matching XR Studio version.
3. Select the template intended for the target and application type.
4. Copy or instantiate the whole template, not a hand-picked subset.
5. Preserve its `project.manifest`, `.mwprj`, configs, render setup, logic entry
   point, build commands, and required content.
6. Add features within the template's existing directory and section
   conventions.
7. Add module content only after inspecting the exact module descriptor and
   manifest.
8. Validate with the target runtime before calling the project complete.

Project names, filenames, folder names, run-configuration names, and module
lists shown by examples are patterns only.

## 5. project.manifest

The exact root is uppercase `<Project>`. Its child `<Framework>` carries
`originalVersion` and `currentVersion`. Content entries describe dependencies
selected by the template.

Required behavior:

- Read the child `Framework.currentVersion`; do not search for an unrelated
  attribute with the same name.
- Treat the complete four-part installed version as the runtime/package
  selector when present.
- Do not silently substitute a newer runtime.
- Do not invent `<Content>` entries or PAK names. Copy them from the selected
  template or exact bundle metadata.
- Do not edit plugin manifest versions as part of XR project creation; XR
  project content versions and this repository's plugin versions are unrelated.

The bundled FT catalogs describe framework 5.3.x. They do not prove that a
5.2.x project supports a 5.3.x node or field.

## 6. project.mwprj

The exact root is lowercase `<project>`. It is XR Studio metadata, not FT XML.
The selected `currentRunCfg` names a `runcfg`; that run configuration supplies
the executable and engine configuration.

The extension's preliminary executable mapping is:

| Executable basename | Modeled target |
|---|---|
| `XRViewer.exe` | `neko` |
| `XRViewerCloud.exe` | `neko` |
| `XRViewerNX.exe` | `nx-windows` |
| `XRViewerNXWeb.exe` | `wasm` |

This mapping does not detect Android or iOS. For mobile builds, inspect the
selected template, build configuration, and target bundle.

Supported `.mwprj` file-section types in the inspected parser are:

- `script`
- `xrsscript`
- `config`
- `graphiccontext`
- `scenario`
- `language`
- `external`
- `shaderlibrary`

When adding a file:

- preserve the path style used by the matching template;
- use the exact supported type;
- keep `.mwprj` sections as IDE organization only;
- do not assume that listing a file makes it a runtime entry point.

## 7. Engine configuration

Engine configuration has an exact `<config>` root and its own nested
`struct`/`item` model. FT parser elements such as `include`, `route`, or runtime
node tags do not belong here.

The inspected runtime uses:

- `Scene.logic` for the FT entry logic; the default is
  `./GameData/Logic/main.xml`, but templates may override it;
- `Graphics.renderSetupFilePath` for render setup;
- `Scene.additionalConf` for additional configuration layers;
- optional project `custom.xml` handling.

Copy the configuration from the exact template. Change a key only after
verifying it against the version-matched configuration loader or official
documentation.

## 8. FT logic and XRS

The project config chooses the main FT file. That FT file can include other
`.xml` and `.xrs` files from the logic path.

Use these references:

- practical FT authoring: [xml_scene.md](xml_scene.md)
- exact FT grammar and command/value DSL:
  [xml_grammar.md](xml_grammar.md)
- exact 5.3.x node and field lookup:
  [xml_reference_data.md](xml_reference_data.md)
- XRS grammar and patterns: [xrs_grammar.md](xrs_grammar.md) and
  [xrs_info.md](xrs_info.md)
- XRS runtime APIs: [xrs_runtime_api.md](xrs_runtime_api.md)

An XML/XRS feature is complete only when include paths, XRS namespaces and
classes, ScriptObject public fields, method names, command arguments, and route
endpoints all agree.

## 9. Modules and plugins

Module configuration is dynamic:

1. `Module.moduleType` selects
   `GameData/Modules/<moduleType>/manifest.xml`.
2. The manifest defines configuration, input, output, and included logic.
3. The instantiated node exposes generated fields based on that manifest.
4. The project manifest and bundle must supply the module content.

Never copy a module declaration or PAK list from an unrelated sample without
verifying the same module version in the target bundle.

Plugin nodes are also bundle- and target-specific. The inspected runtime does
not expose the desktop plugin load/fallback path on NX.

## 10. Render setup

Render setup has an exact `<renderSetup>` root. The parser uses `Viewport` and
`Layer` structures with target-dependent layer types. The inspected source
contains layer types including:

- `sceneDefault`
- `sceneDofHdrB`
- `sceneFGI`
- `2dOverlay`
- `postProcess`
- `video`
- `mixer`

These are not universally portable. In the inspected NX path, some desktop
layers are downgraded or unsupported, including post-process, video, and mixer
paths.

Preserve the render setup supplied by the chosen template. This knowledge pack
does not claim a complete render-setup schema.

## 11. Typical directories are not a schema

Projects commonly contain a root config, project metadata, and `GameData`
subdirectories for logic, models, textures, languages, shaders, and viewports.
Specific templates add, remove, or rename directories and files.

Do not create a folder merely because another project has it. Create or retain
directories required by:

- the selected template;
- paths in engine configuration;
- `.mwprj` sections;
- module and plugin manifests;
- FT and XRS includes;
- asset references;
- build and deployment commands.

### 11.1 GameData Directory

#### Structure
```
GameData/
├── Logic/                  # Scripts and scene logic
├── configuration/          # Runtime configuration files
├── Fonts/                  # Font resources
├── hdr/                    # HDR environment maps
├── Languages/              # Localization files
├── Menutextures/           # UI textures
├── Models/                 # 3D models
├── Movies/                 # Video files
├── Probes/                 # Light probes
├── Shaders/                # Custom shaders
├── Sounds/                 # Audio files
├── Textures/               # Texture assets
└── Viewport/               # Render setup files
```

#### Logic Directory (Primary Development)
```
GameData/Logic/
├── viewer_cloud_main.xml   # Main entry point
├── common/
│   ├── settings.xml        # Global defines
│   ├── utilities.xml       # Shared utilities
│   ├── app_manager.xrs     # Application state
│   └── cfg.xml             # Configuration
├── modules/
│   └── modules.xml         # Module declarations
├── navigation/
│   ├── navigation_logic.xml
│   └── navigation_logic.xrs
├── rpc/
│   ├── _cloud_manager.xml  # RPC setup
│   ├── _rpc_response_templates.xml
│   ├── _rpc_mandatory_behaviours.xml
│   └── feature/
│       ├── feature_logic.xml
│       └── feature_logic.xrs
├── scenegraph/
│   ├── scenegraph_definitions.xml
│   └── scenegraph_utils.xrs
├── UnitTestFramework/
│   ├── unit_test_manager.xml
│   └── unit_test_manager.xrs
├── user/
│   └── graphic_context.xml # 3D scene setup
└── Visuals/
    └── visual_options.xml
```

## 12. Validation checklist

- `project.manifest` has the intended `Framework.currentVersion`.
- The exact package and runtime are installed or their absence is reported.
- `project.mwprj.currentRunCfg` resolves to an existing run configuration.
- The executable maps to the intended target, or the target is obtained from
  the mobile/build configuration.
- `engineConfig` exists.
- `Scene.logic` exists and has the expected XML family.
- `Graphics.renderSetupFilePath` exists.
- Every `.mwprj` file type is supported.
- Every FT include resolves with exact casing.
- Every module and plugin dependency exists in the target bundle.
- FT XML and XRS cross-references agree.
- XML is well-formed and editor diagnostics are reviewed.
- The project launches with the exact target runtime.

If launch validation cannot be performed, state that explicitly; do not replace
it with editor acceptance.
