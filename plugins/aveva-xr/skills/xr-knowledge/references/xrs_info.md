# XRS authoring patterns

This reference contains source-aligned XRS patterns for XR Framework 5.3.0 at
revision `a0026903ec6745e10d0f32c35d4a91a187f747e3`.

Read [xrs_grammar.md](xrs_grammar.md) before authoring syntax and
[xrs_runtime_api.md](xrs_runtime_api.md) before selecting methods. Examples in
this file use explicit placeholders where project-specific node, field,
module, and class names are required.

## Contents

1. Class organization and visibility
2. XML-instantiated ScriptObjects
3. Initialization and dependency waiting
4. Async workflows
5. Scene and node interaction
6. Collections
7. JSON
8. Error handling
9. Inheritance
10. Active unit-test pattern
11. Naming guidance
12. Common failure patterns

## 1. Class organization and visibility

```xrs
namespace Feature
{
    class Handler
    {
        private bool initialized = false;
        private var dependency = null;

        public bool enabled = true;
        public string state = "created";

        Handler()
        {
        }

        private void InitializeState()
        {
        }

        public void Execute()
        {
        }
    }
}
```

The compiler defaults members to public. Declare implementation fields and
methods `private` explicitly. This is especially important for a
`ScriptObject`, because public instance fields and methods are exposed to the
scene as XRS-backed FT fields.

Use one declaration per field or local statement. Do not copy C# conventions
that are absent from [xrs_grammar.md](xrs_grammar.md).

## 2. XML-instantiated ScriptObjects

### 2.1 XRS side

```xrs
namespace Feature
{
    class Handler
    {
        public bool enabled = true;
        public string state = "created";

        Handler()
        {
        }

        public void Run()
        {
            if (!enabled)
            {
                return;
            }

            state = "running";
        }
    }
}
```

### 2.2 FT XML side

```xml
<include name="feature/handler.xrs" />
<ScriptObject
    name="Feature_Handler"
    class="Feature::Handler"
    enabled="true" />
```

The XML fragment must be included under a verified FT context. Validate:

- the `.xrs` include precedes the `ScriptObject`;
- the path casing matches the filesystem;
- `Feature::Handler` exists;
- the class has a usable zero-argument constructor;
- `enabled` is a public field with a compatible type;
- XML-invoked methods are public and synchronous.

Private and static fields are not instance fields on the ScriptObject. Public
static fields and methods belong to the generated `ScriptClass`, not an
instance.

## 3. Initialization and dependency waiting

### 3.1 Constructor plus lazy initialization

```xrs
namespace Feature
{
    class Handler
    {
        private bool initialized = false;
        private var dependency = null;

        Handler()
        {
            Runtime::Environment.StartAsync(InitializeWhenReady());
        }

        private async void InitializeWhenReady()
        {
            wait(!Runtime::Scene.ExistsNode("VERIFIED_DEPENDENCY"));
            dependency = Runtime::Scene.GetNode("VERIFIED_DEPENDENCY");
            initialized = true;
        }

        public bool TryRun()
        {
            if (!initialized)
            {
                return false;
            }

            return true;
        }
    }
}
```

`wait(condition)` suspends while the condition is true. Therefore
`wait(!ExistsNode(...))` resumes when the node exists.

Do not invent `VERIFIED_DEPENDENCY`. Replace it only after checking the target
project.

### 3.2 Public XML configuration

```xrs
class ConfiguredHandler
{
    public string instanceName = "";
    public bool enabled = true;

    ConfiguredHandler()
    {
        Runtime::Environment.StartAsync(Initialize());
    }

    private async void Initialize()
    {
        wait(instanceName == "");
        Runtime::Environment.Print("instance=" + instanceName);
    }
}
```

The parser creates and imports ScriptObject fields before invoking the
zero-argument constructor. A constructor can therefore read public values
provided by XML.

## 4. Async workflows

### 4.1 Synchronous XML entry point

An XML `<execute script="...">` target must be synchronous in the audited
runtime. Use a synchronous wrapper:

```xrs
public void StartWork()
{
    Runtime::Environment.StartAsync(DoWork());
}

private async void DoWork()
{
    wait(!Runtime::Scene.ExistsNode("VERIFIED_NODE"));
    Runtime::Environment.Print("ready");
}
```

### 4.2 Waiting for a state transition

```xrs
private async void WaitUntilIdle()
{
    wait(isProcessing);
    state = "idle";
}
```

The method resumes when `isProcessing` becomes false.

### 4.3 Frame/time helper

The core language does not expose a built-in `waitFrames` function. Projects
commonly provide one in utility XRS:

```xrs
public static bool WaitFrames(int currentFrame, int frameCount)
{
    return currentFrame < frameCount;
}
```

Usage:

```xrs
private async void Delay()
{
    int frame = 0;
    wait(Feature::WaitUtilities.WaitFrames(frame++, 10));
}
```

The helper class and method must exist in the selected project. Do not emit
`WaitFrames` as though it were a runtime API.

### 4.4 Recursive async cycle

```xrs
private async void Poll()
{
    wait(!Runtime::Scene.ExistsNode("VERIFIED_NODE"));

    if (keepPolling)
    {
        Runtime::Environment.StartAsync(Poll());
    }
}
```

Every recursive cycle must contain a real wait condition or another
version-matched scheduling boundary. Recursing without suspension can starve
the update loop.

## 5. Scene and node interaction

### 5.1 Safe node lookup

```xrs
if (Runtime::Scene.ExistsNode("VERIFIED_NODE"))
{
    var node = Runtime::Scene.GetNode("VERIFIED_NODE");
    string current = node.output;
    node.input = "new value";
}
```

Direct field access is valid only for a field exposed by the concrete runtime
node. Use [xml_reference_data.md](xml_reference_data.md) for static 5.3.x node
fields and inspect module, plugin, or ScriptObject sources for dynamic fields.

### 5.2 Field-path API

```xrs
string current =
    Runtime::Scene.GetFieldValue("VERIFIED_NODE.output");

Runtime::Scene.SetFieldValue(
    "VERIFIED_NODE.input",
    "new value"
);
```

The APIs do not validate a guessed field name for the author. Verify existence,
access, and type compatibility before emitting the path.

### 5.3 Static cross-class access

```xrs
int value = OtherNamespace::Utilities.counter;
OtherNamespace::Utilities.Process();
```

The referenced class must already be loaded and the member must be static and
public.

### 5.4 Scene string resolution

```xrs
string resolved =
    Runtime::Scene.Resolve("[@VERIFIED_NODE.output]");
```

Resolver syntax belongs to the FT value language. Use
[xml_grammar.md](xml_grammar.md) and exact project identifiers.

## 6. Collections

### 6.1 Lists

```xrs
List<string> items;
items.Add("first");
items.AddIfUnique("second");

foreach (string item in items)
{
    Runtime::Environment.Print(item);
}

if (items.Contains("first"))
{
    int index = items.IndexOf("first");
    string value = items[index];
}

List<string> copy = items.Clone();
```

`List.Add` is valid. `Dictionary.Add` is not.

### 6.2 Dictionaries

```xrs
Dictionary<string,string> values;
values.Set("first", "one");
values.Set("second", "two");

if (values.ContainsKey("first"))
{
    string value = values["first"];
}

List<string> keys = values.Keys;
Dictionary<string,string> copy = values.Clone();
values.Remove("second");
```

Use `Set(key, value)` for insertion and replacement.

### 6.3 Type restrictions

XRS collections are implemented over the runtime `FTValue` type system, not
general C# generics. Use type combinations demonstrated by the exact
framework tests. Do not assume nested generic collections or method-local JSON
collections work.

## 7. JSON

### 7.1 Create and read

```xrs
Json payload = '{"name":"example","items":[]}';

string name = payload.GetValue("$.name");
int count = payload.GetArrayLength("$.items");

if (payload.Exists("$.metadata"))
{
    Json metadata = payload.GetObject("$.metadata");
}
```

`GetObject` and `GetArray` require an existing value of the expected JSON kind.
They do not create missing paths.

### 7.2 Add and update

```xrs
Json payload = '{"items":[]}';

payload.AddObject("$", "metadata");
payload.AddValue("$.metadata", "count", "integer");
payload.SetValue("$.metadata.count", 1, "integer");

payload.AddArray("$", "results");
payload.AddValue("$.metadata", "status", "string");
payload.SetValue("$.metadata.status", "ready", "string");
```

Use the exact type labels documented in
[xrs_runtime_api.md](xrs_runtime_api.md).

### 7.3 Clone by serialization

The audited `Json` clone behavior aliases the same wrapper. When an independent
JSON value is required, serialize and import:

```xrs
Json template = '{"state":"created"}';
Json working = template.ToString();
working.SetValue("$.state", "running", "string");
```

### 7.4 Remove and enumerate

```xrs
List<string> children = payload.GetChildren("$.metadata");
payload.Rem("$.metadata.count");
```

## 8. Error handling

### 8.1 Guard clauses

```xrs
public bool TryProcess(Json request)
{
    if (!initialized)
    {
        return false;
    }

    if (!request.Exists("$.params"))
    {
        return false;
    }

    return true;
}
```

Use `== null` for `var` object handles such as the result of `GetNode`. A
declared `Json` value is created as a JSON wrapper; comparing it with `null`
does not implement a safe missing-request check. Validate its required paths
with `Exists`.

### 8.2 Try/catch/finally

```xrs
try
{
    Process();
}
catch (Exception e)
{
    Runtime::Environment.Print(e.message);
}
finally
{
    completed = true;
}
```

Do not return from a `finally` block.

### 8.3 Throw

```xrs
throw new Exception("ValidationError", "Invalid request");
```

This `new` form is special exception syntax. General object construction is
not supported.

## 9. Inheritance

```xrs
namespace Feature
{
    class BaseHandler
    {
        public bool enabled = true;

        public virtual void Process()
        {
        }
    }

    class SpecializedHandler : BaseHandler
    {
        public override void Process()
        {
            if (!enabled)
            {
                return;
            }

            Runtime::Environment.Print("processing");
        }
    }
}
```

The base method must be `virtual`; the replacement must be `override`.
`protected` is not supported. Use public fields/methods for members that a
derived class must access, or redesign the shared behavior around public
methods.

Do not infer C# base-constructor syntax. XML-instantiated classes should use a
zero-argument constructor, and any base initialization pattern must be
verified against the target framework examples.

## 10. Active unit-test pattern

The XR Framework 5.3.0 unit-test module discovers tests through XRS attributes
and reflection. Do not use a per-class `runAllTests` loop.

### 10.1 Test class contract

```xrs
namespace UnitTests
{
    [UnitTest(area="feature", order="0")]
    class FeatureTests
    {
        public int performed;
        public Dictionary<string,string> failedTests;

        [TestSetup]
        public async void SetUp()
        {
            try
            {
                // Arrange shared state.
            }
            catch (Exception e)
            {
                failedTests.Set("SetUp", e.message);
            }
            finally
            {
                performed++;
            }
        }

        [UnitTest(order="0")]
        public async void TestBehavior()
        {
            try
            {
                bool actual = true;
                Runtime::Environment.Assert(
                    actual == true,
                    "TestBehavior failed"
                );
            }
            catch (Exception e)
            {
                failedTests.Set("TestBehavior", e.message);
            }
            finally
            {
                performed++;
            }
        }

        [TestCleanup]
        public async void CleanUp()
        {
            try
            {
                // Restore shared state.
            }
            catch (Exception e)
            {
                failedTests.Set("CleanUp", e.message);
            }
            finally
            {
                performed++;
            }
        }
    }
}
```

### 10.2 Why the fields and increments matter

The active runner:

1. discovers classes and methods by attributes;
2. creates a `ScriptObject` for each test class;
3. sets `classObj.performed = 0`;
4. invokes the selected method asynchronously;
5. waits while `classObj.performed == 0`;
6. reads `classObj.failedTests`.

Therefore:

- `performed` and `failedTests` must be public instance fields;
- every setup, test, and cleanup path must increment `performed`;
- place the increment in `finally` so failures cannot leave the runner waiting;
- record failures with `failedTests.Set(testName, e.message)`;
- the class-level `UnitTest` attribute requires both `area` and integer
  `order`;
- method-level `order` is optional; methods without it run after ordered
  methods;
- use unique method order values where deterministic ordering is required.

### 10.3 Project integration

The test project must include:

- the test `.xrs` file;
- the version-matched `UnitTestModule`;
- the project configuration that enables `app.debug.runUnitTests`;
- any test assets and target-specific setup.

With the standard `UT_` runner configuration, the discovered class's qualified
name must contain `UnitTests`; the example uses namespace `UnitTests` for that
reason. The PSR runner configuration expects `PSR`. Preserve the exact
`conf_classPrefix` and naming filter from the version-matched UnitTestModule.

Do not create or register tests through the obsolete
`app.debug.unitTests` list.

## 11. Naming guidance

The following are advisory repository conventions, not compiler rules:

| Item | Common pattern |
|---|---|
| Namespace | PascalCase |
| Class | PascalCase |
| Public method | Project-dependent PascalCase or camelCase |
| Private method/field | camelCase |
| Unit-test file | `ut_Feature.xrs` or the local project convention |
| Feature logic | `feature_logic.xrs` |

Follow the conventions of the target project. Preserve existing public names
because XML routes, commands, reflection attributes, and external callers may
depend on them.

## 12. Common failure patterns

| Avoid | Reason | Use instead |
|---|---|---|
| `Dictionary.Add(k, v)` | Method does not exist | `Dictionary.Set(k, v)` |
| `vector.normalize()` | Wrong casing | `vector.Normalize()` |
| `vector.dot(other)` | Method does not exist | `vector * other` |
| `vector.cross(other)` | Method does not exist | `vector3 ^ other` |
| `matrix.Identity()` as a value | Instance mutator, not static factory | Declare `matrix m; m.Identity();` |
| `quaternion.Identity()` | Method does not exist | Verified literal/value or matrix conversion |
| `Runtime::Math.Ceil()` | Wrong name | `Runtime::Math.Ceiling()` |
| `Runtime::Math.Pow()` | Not registered | A verified alternative for the exact exponent |
| `protected` | Unsupported modifier | `public`, `private`, or redesign |
| `do ... while` | Unsupported statement | `while` |
| `new Handler()` | General construction unsupported | XML `ScriptObject` or static XRS design |
| `1e-3` numeric literal | Exponent lexing unsupported | Decimal literal |
| `++value` | Prefix increment unsupported | `value++` |
| `wait(...)` in sync method | Runtime error | Mark method `async` and schedule it |
| Recursive async call without wait | Can starve the update loop | Add a real wait/scheduling boundary |
| Guessed node or field path | Runtime lookup failure | Verify against exact project/bundle |
| Manual `runAllTests` registration | Obsolete active test model | Attribute/reflection test workflow |
