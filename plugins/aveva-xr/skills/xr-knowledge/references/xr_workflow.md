# XR Development Workflow

Development lifecycle, build process, and deployment for XR projects.

---

## 1. Development Environment

### 1.1 Tools

| Tool | Purpose |
|------|---------|
| XR Studio | Primary IDE for XR projects |
| Text Editor/VS Code | XRS/XML editing |
| XRViewer*.exe | Runtime executables |

Before authoring project XML, follow
[xml_scene.md](xml_scene.md) and [xml_grammar.md](xml_grammar.md). XR Studio
editor acceptance is preliminary; the selected target runtime remains the
compatibility check.

### 1.2 IDE: XR Studio
- Project management via `.mwprj`
- Visual editing of graphic contexts
- Run configurations
- Debugging and logging

---

## 2. Development Cycle

```
┌─────────────────┐
│  Create/Edit    │
│  XRS & XML      │
└────────┬────────┘
         │
         ▼
┌─────────────────┐
│  Run in IDE     │
│  (Hot Reload)   │
└────────┬────────┘
         │
         ▼
┌─────────────────┐
│  Debug/Test     │
│  (Logs/Console) │
└────────┬────────┘
         │
         ▼
┌─────────────────┐
│  Unit Tests     │
│  (Optional)     │
└────────┬────────┘
         │
         ▼
┌─────────────────┐
│  Build Release  │
└─────────────────┘
```

---

## 3. Creating a Feature

### 3.1 Step-by-Step

1. **Create folder** in `GameData/Logic/`
   ```
   Logic/myfeature/
   ```

2. **Create an included XML setup** (`myfeature_logic.xml`)
   ```xml
   <?xml version="1.0" encoding="utf-8" ?>
   <ft type="script" version="1">
       <include name="myfeature/myfeature_logic.xrs" />
       <ScriptObject name="MyFeature_Handler" class="MyFeature::Handler" />
   </ft>
   ```

   The runtime nodes in this file receive the parent of the XML `include`.
   Therefore this setup file must be included from inside an existing,
   version-matched FT context; it is not a standalone root entry point.

3. **Create XRS implementation** (`myfeature_logic.xrs`)
   ```xrs
   namespace MyFeature
   {
       class Handler
       {
           private bool verbose = false;
           
           Handler()
           {
               if (Runtime::Scene.ExistsDefine("app.debug.verbose"))
               {
                   string verboseText =
                       Runtime::Scene.GetDefine("app.debug.verbose");
                   verbose =
                       verboseText.ToLowerInvariant() == "true";
               }
           }
           
           public void process()
           {
               if (verbose)
                   Runtime::Environment.Print("Processing...");
           }
       }
   }
   ```

4. **Include inside an existing verified context in the main FT file**
   ```xml
   <!-- This fragment belongs inside the template's existing context element. -->
   <include name="myfeature/myfeature_logic.xml" />
   ```

5. **Add to project** (`.mwprj`)
   ```xml
   <section name="MyFeature">
       <file path="\GameData\Logic\myfeature\myfeature_logic.xml" type="script" />
       <file path="\GameData\Logic\myfeature\myfeature_logic.xrs" type="xrsscript" />
   </section>
   ```

---

## 4. Running & Testing

### 4.1 Run Configurations

| Configuration | Use Case |
|---------------|----------|
| NX | Local development/testing |
| WASM | Web/cloud testing |
| NEKO | Legacy compatibility |
| *-UNIT-TESTS | Automated testing |
| *-PSR-TESTS | PSR testing |

### 4.2 Debug Logging
```xrs
// Enable verbose mode in settings.xml
// <define name="app.debug.verbose" value="true" />

if (verbose)
    Runtime::Environment.Print("Debug: " + value);
```

### 4.3 Log Output
- Check `engine.log` in project root
- Console output in IDE
- Use `patch name="logManager" level="DEBUG"` for detailed logs

### 4.4 XR Studio Graphic Context Editor Log
- `engineering.log` is the XR Studio host and Graphic Context Editor log. Its conventional path is `%APPDATA%\AVEVA XR Studio\engineering.log`; when the installed application product name differs, the directory is `%APPDATA%\<Application Product Name>\`.
- The file is per XR Studio product installation and user profile, not per project. Correlate it to the project by its working-directory entries before diagnosing project behavior.
- Use it to diagnose a project run in XR Studio's Graphic Context Editor, including editor-hosted scene initialization, XRS parsing, graphic-context setup, and Studio/editor errors.
- `engineering.log` is separate from project-root `engine.log`. It is evidence of the editor-hosted run and does not prove standalone XRViewer behavior.

---

## 5. Unit Testing

XR Framework 5.3.0 uses the attribute/reflection workflow documented in
[xrs_info.md](xrs_info.md#10-active-unit-test-pattern):

- `[UnitTest(area="...", order="...")]` identifies a test class.
- `[UnitTest(order="...")]` identifies a test method.
- `[TestSetup]` and `[TestCleanup]` identify optional lifecycle methods.
- The runner creates ScriptObjects and invokes discovered methods through
  `Runtime::Reflection`.
- Test classes expose public `performed` and `failedTests` fields.
- Every setup, test, and cleanup path increments `performed`, normally in
  `finally`, so the runner cannot wait forever.
- With the standard `UT_` prefix, the qualified class name must contain
  `UnitTests`; the PSR configuration expects `PSR`.
- Class-level `UnitTest` metadata requires `area` and `order`; method-level
  `order` is optional.

### 5.2 Running Tests
1. Include the test `.xrs` file in the project logic.
2. Include and configure the version-matched `UnitTestModule`.
3. Set `app.debug.runUnitTests` through the matching test configuration.
4. Select the template-provided `*-UNIT-TESTS` run configuration.
5. Check the runtime log and generated test report.

Do not maintain the obsolete `app.debug.unitTests` registration list. The
active runner discovers classes and methods from XRS attributes.

---

## 6. Build & Release

### 6.1 Build Commands (from .mwprj)

| Command | Purpose |
|---------|---------|
| Delete Cache | Clear generated files |
| Make Release Module | Build for deployment |
| Make Release Module Mobile | Mobile build |
| Make Release Module Cloud | Cloud/web build |
| Make Installer | Create installer package |

### 6.2 Build Process
```
External Command Execution
    ↓
%ENGDIR%\tools\make_release\*.bat
    ↓
├── Package scripts
├── Bundle modules
├── Generate PAK files
└── Create output folder
```

### 6.3 Release Artifacts
```
_release/
├── GameData/       # Packaged content
├── *.pak           # Module packages
└── config.xml      # Release config
```

---

## 7. Configuration Management

### 7.1 Environment-Specific
```
config.xml              # Base/default
config_ut.xml           # Unit tests
config_psr.xml          # PSR tests
config_oculus.xml       # Oculus VR
config_openxr.xml       # OpenXR
```

### 7.2 Application Configs
```xml
<!-- In GameData/configuration/ -->
neko-cloud-unit-test.xml
neko-cloud-psr-tests.xml
```

### 7.3 Define Hierarchy
```xml
<!-- settings.xml - base defines -->
<define name="app.debug.verbose" value="false" />
<define name="app.debug.runUnitTests" value="false" />

<!-- Override in test configs -->
<define name="app.debug.runUnitTests" value="true" overwrite="true" />
```

---

## 8. Module Integration

### 8.1 Adding a Module
1. Reference PAK in manifest
2. Declare in `modules.xml`
3. Configure routes and actions
4. Create wrapper/handler XRS

### 8.2 Module Workflow
```
modules.xml (declaration)
    ↓
version-matched Module declaration from its manifest
    ↓
Routes (input/output connections)
    ↓
Handler XRS (business logic)
```

---

## 9. Cloud/RPC Development

### 9.1 RPC Command Structure
```
_cloud_manager.xml          # Setup
_rpc_response_templates.xml # JSON templates
_rpc_mandatory_behaviours.xml # Required commands
feature/
    feature_logic.xml       # Command registration
    feature_logic.xrs       # Implementation
```

### 9.2 Implementing RPC Command
1. Create handler class
2. Register in XML
3. Process JSON request
4. Return JSON response

```xrs
public void handleRequest(Json request)
{
    string id = request.GetValue("$.id");
    Json params = request.GetObject("$.params");
    
    // Process...
    
    Json response = responseTemplate.ToString();
    response.SetValue("$.id", id, "string");
    response.SetValue("$.result.success", true, "bool");
    
    // Send response
}
```

---

## 10. Best Practices

### 10.1 Development
- Use `verbose` flag for debug logging
- Test features in isolation
- Keep XRS classes focused (single responsibility)
- Document complex logic

### 10.2 Organization
- One feature per folder
- Consistent naming (feature_logic.xml/xrs)
- Group related defines
- Use sections in .mwprj

### 10.3 Testing
- Write unit tests for logic
- Use PSR tests for integration
- Test on all target platforms
- Check logs for errors

### 10.4 Performance
- Use async for long operations
- Avoid polling without frame waits
- Cache node references
- Minimize JSON parsing

---

## 11. Troubleshooting

### 11.1 Common Issues

| Issue | Solution |
|-------|----------|
| Node not found | Check lazy init, wait for existence |
| Infinite loop | Add frame wait in async loops |
| JSON parse error | Validate JSON syntax |
| Route not firing | Check condition expression |
| Script not loading | Verify include path |

### 11.2 Debug Steps
1. Enable verbose logging
2. Check `engine.log`
3. Add `Runtime::Environment.Print()` statements
4. Verify node existence with `ExistsNode()`
5. Check define values

### 11.3 Log Levels
```xml
<patch name="logManager" level="DEBUG" />
<!-- DEBUG, INFO, WARNING, ERROR -->
```

---

## 12. Deployment Targets

| Target | Config | Executable |
|--------|--------|------------|
| Windows Desktop | win64-nx | XRViewerNX.exe |
| Web/Cloud | win64-nx_cloud | XRViewerNXWeb.exe |
| Oculus | config_oculus.xml | XRViewerNX.exe |
| OpenXR | config_openxr.xml | XRViewerNX.exe |
| iOS | ios-nx | (iOS build) |
| Android | android-nx | (Android build) |
