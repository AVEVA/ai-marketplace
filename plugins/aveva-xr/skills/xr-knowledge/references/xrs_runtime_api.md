# XRS runtime API reference

This reference describes the XRS runtime surface registered by XR Framework
5.3.0 at source revision
`a0026903ec6745e10d0f32c35d4a91a187f747e3`.

Names and casing are exact. XRS dispatch is case-sensitive.

Read [xrs_grammar.md](xrs_grammar.md) for language syntax and
[xrs_reference_data.md](xrs_reference_data.md) for provenance, evidence
precedence, and target limits.

## Contents

1. Runtime namespaces
2. `Runtime::Scene`
3. `Runtime::Environment`
4. `Runtime::Math`
5. `Runtime::Command`
6. `Runtime::Reflection`
7. `Runtime::Test`
8. Built-in type members
9. Async calls
10. API validation checklist

## 1. Runtime namespaces

The audited runtime registers:

- `Runtime::Scene`
- `Runtime::Environment`
- `Runtime::Math`
- `Runtime::Command`
- `Runtime::Reflection`
- `Runtime::Test`

This list covers fixed XRS runtime registrations. It does not enumerate
scene-defined `SFunction` fields, user classes, module fields, or plugin APIs.

Shared registration does not prove that every operation succeeds on every
target. For example, a `Runtime::Command` call can reach a command whose
implementation is unavailable on NX. Check the exact framework target and the
matching command semantics in [xml_grammar.md](xml_grammar.md).

## 2. `Runtime::Scene`

### 2.1 Registered members

| Member | Returns | Audited contract |
|---|---|---|
| `GetNode(name)` | `var` | Returns the named scene node object, or a null object when absent |
| `ExistsNode(name)` | `bool` | Tests whether a scene node exists |
| `GetFieldValue(fieldPath)` | value type | Converts the named FT field into its XRS value |
| `SetFieldValue(fieldPath, value)` | `void` | Copies an XRS value into the named FT field |
| `ExistsDefine(name)` | `bool` | Tests whether a define exists |
| `GetDefine(name)` | `string` | Returns the define text |
| `ExecuteSFunction(fieldPath)` | `string` | Executes an `SFunction` field with no value |
| `ExecuteSFunction(fieldPath, value)` | `string` | Executes an `SFunction` field with one string value |
| `Resolve(value)` | `string` | Applies the scene string resolver |
| `EnumerateNodes(filter)` | `List<string>` | Returns node names selected by the scene enumerator |
| `EnumerateFields(filter)` | `List<string>` | Returns field names selected by the scene enumerator |
| `EnumerateGroups(filter)` | `List<string>` | Returns group names selected by the scene enumerator |

The precise filter language for the three enumeration methods belongs to the
scene manager, not the XRS grammar. Use only a filter demonstrated by the
version-matched project or source.

### 2.2 Node and field access

```xrs
if (Runtime::Scene.ExistsNode("verifiedNode"))
{
    var node = Runtime::Scene.GetNode("verifiedNode");
    string value = node.output;
}

string value = Runtime::Scene.GetFieldValue("verifiedNode.output");
Runtime::Scene.SetFieldValue("verifiedNode.input", "new value");
```

`GetNode` does not throw merely because the node is absent; it returns a null
object. Check `ExistsNode` or compare the result with `null` before field
access.

Field names, access, and value compatibility come from the exact runtime node,
module manifest, plugin, or XRS class. Do not infer them from these methods.

### 2.3 Defines

```xrs
if (Runtime::Scene.ExistsDefine("feature.enabled"))
{
    string enabledText = Runtime::Scene.GetDefine("feature.enabled");
}
```

`GetDefine` returns text. Assigning it to another built-in type relies on that
type's conversion behavior and the actual define value.

### 2.4 Scene functions

```xrs
string result = Runtime::Scene.ExecuteSFunction(
    "verifiedNode.functionField",
    "optional value"
);
```

The first argument must resolve to an existing FT field of type `SFunction`.
The method accepts zero or one value argument, not a variadic argument list.
Function names such as `sg.*` are project scene fields, not guaranteed members
of `Runtime::Scene`.

## 3. `Runtime::Environment`

| Member | Returns | Audited contract |
|---|---|---|
| `Print(value)` | `void` | Writes an XRS log message using `value.ToString()` |
| `Assert(condition, message)` | `void` | Throws an assertion exception when the condition is false |
| `GetTimeFromStartup()` | `double` | Returns scene-manager time since startup |
| `GetDeltaTime()` | `double` | Returns the current sensor/update delta time |
| `StartAsync(asyncCall)` | `void` | Schedules an async XRS method call |
| `MatchRegex(value, pattern)` | `bool` | Tests a string against a cached regular expression |
| `GetNodeName(node)` | `string` | Returns the name string for an XRS node object |

Examples:

```xrs
Runtime::Environment.Print("state=" + state);
Runtime::Environment.Assert(count > 0, "count must be positive");

double elapsed = Runtime::Environment.GetTimeFromStartup();
double delta = Runtime::Environment.GetDeltaTime();
bool valid = Runtime::Environment.MatchRegex(name, "^[A-Za-z_]+$");

Runtime::Environment.StartAsync(WaitForReady());
```

`StartAsync` expects an async method call. See
[xrs_grammar.md](xrs_grammar.md) for `wait` semantics.

## 4. `Runtime::Math`

`PI` and `E` are value-like members and are used without parentheses:

```xrs
double halfTurn = Runtime::Math.PI;
double naturalBase = Runtime::Math.E;
```

### 4.1 Registered members

| Member | Returns | Notes |
|---|---|---|
| `PI` | `double` | Mathematical pi |
| `E` | `double` | Natural logarithm base |
| `Abs(value)` | same numeric family | Accepts `int` or `double` |
| `Acos(value)` | `double` | Radians |
| `Asin(value)` | `double` | Radians |
| `Atan(value)` | `double` | Radians |
| `Atan2(y, x)` | `double` | Radians |
| `Ceiling(value)` | `double` | Exact name is `Ceiling`, not `Ceil` |
| `Cos(value)` | `double` | Input in radians |
| `Exp(value)` | `double` | Natural exponential |
| `Max(a, b)` | same numeric family | Both operands must match `int` or `double` |
| `Min(a, b)` | same numeric family | Both operands must match `int` or `double` |
| `Round(value)` | `double` | Uses runtime numeric rounding |
| `Floor(value)` | `double` | Rounds down |
| `Sign(value)` | `int` | Accepts `int` or `double` |
| `Sin(value)` | `double` | Input in radians |
| `Sqrt(value)` | `double` | Square root |
| `Tan(value)` | `double` | Input in radians |
| `Truncate(value)` | `double` | Removes fractional digits |
| `Clamp(value, min, max)` | same numeric family | All three values must match `int` or `double` |
| `DegToRad(value)` | `double` | Degrees to radians |
| `RadToDeg(value)` | `double` | Radians to degrees |

`Pow` is not registered in the audited XRS runtime.

## 5. `Runtime::Command`

`Runtime::Command` exposes selected FT command operations to XRS. Every call
uses named arguments:

```xrs
Runtime::Command.set(
    name:"verifiedNode.input",
    value:"false"
);
```

Both `:` and `=` are accepted between an argument name and value. Prefer `:`
because it clearly distinguishes command arguments from XRS assignment.

### 5.1 Invocation contract

- Argument names must match the corresponding FT command parameters.
- Every evaluated argument must be an XRS `string`.
- Convert structured or numeric values with `ToString()` when necessary.
- Missing, extra, and target-incompatible parameters fail in the underlying FT
  command implementation.
- Use the command statement table in
  [xml_grammar.md](xml_grammar.md) for exact per-command parameters and target
  constraints.

### 5.2 Registered command names

| Registered member | Purpose |
|---|---|
| `changecontext` | Change the active context |
| `addcontext` | Add a context |
| `delcontext` | Remove a context |
| `setrenderpriority` | Change render priority |
| `meshchangetexture` | Change a mesh texture |
| `exit` | Exit the application |
| `debug` | Write desktop debug output |
| `log` | Write a runtime log entry |
| `writefile` | Write a template or binary file |
| `writefield` | Serialize a field to a file |
| `readfield` | Import a field from a file |
| `setalias` | Set a node alias |
| `setskyparam` | Set a sky parameter |
| `execute` | Invoke an FT command or synchronous XRS method |
| `createnode` | Create a runtime node |
| `deletenode` | Delete a runtime node |
| `createroute` | Create a route |
| `createshare` | Create a shared field |
| `deleteshare` | Delete a shared field |
| `set` | Set a field or command-local value |
| `copy` | Copy a field value |
| `modify` | Apply a field-type-specific modification |
| `texturetobinary` | Encode a texture into a binary field |
| `binarytotexture` | Decode a binary field into a texture |
| `delroute` | Delete a route |

Example with a structured value:

```xrs
vector3 position = {0, 0, 0};
Runtime::Command.createnode(
    name:"createdNode",
    nodeType:"VerifiedRuntimeType",
    position:position.ToString()
);
```

This is only a calling-shape example. Confirm that the selected node type can
be created at runtime and that `position` is a writable field for the exact
target.

## 6. `Runtime::Reflection`

### 6.1 Discovery

| Member | Returns | Audited contract |
|---|---|---|
| `EnumerateClasses()` | `List<string>` | User-class names, excluding system classes |
| `EnumerateClassesForAttribute(attribute)` | `List<string>` | User classes carrying the attribute |
| `EnumerateMethods()` | `List<string>` | Method names formatted as `Class.method` |
| `EnumerateMethodsForClass(className)` | `List<string>` | Methods declared or inherited by the class model |
| `EnumerateMethodsForAttribute(attribute)` | `List<string>` | Class method definitions carrying the attribute |
| `EnumerateSScriptMethodsForAttribute(attribute)` | `List<string>` | Scene `SScriptMethod` field names carrying the attribute |
| `GetAttributesForClass(className)` | `List<string>` | Attribute names on the user class |
| `GetAttributesForMethod(methodFieldName)` | `List<string>` | Attributes on an existing scene `SScriptMethod` field |
| `GetParametersForAttribute(target, attribute)` | `Dictionary<string,string>` | Attribute parameters for a class, class method, or scene `SScriptMethod` |

`GetAttributesForMethod` does not accept an arbitrary `Class.method`
definition name. It resolves the supplied value as a scene field and expects
that field to be `SScriptMethod`.

`GetParametersForAttribute` accepts:

- a class name;
- a `Class.method` definition name;
- a scene `SScriptMethod` field name.

### 6.2 Dynamic execution

```xrs
List<string> methods =
    Runtime::Reflection.EnumerateSScriptMethodsForAttribute("Handler");

Runtime::Reflection.ExecuteSScriptMethod(methods[0]->());
Runtime::Reflection.ExecuteSScriptMethod(methods[1]->(argument1, argument2));
```

`ExecuteSScriptMethod` uses the special `methodField->(arguments)` syntax. The
string before `->` must identify an existing ScriptClass or ScriptObject
method field in the scene.

The method returns the invoked method's XRS result.

## 7. `Runtime::Test`

### 7.1 `GetCodeCoverageInfo`

| Form | Returns | Contract |
|---|---|---|
| `GetCodeCoverageInfo()` | `Json` | Coverage for eligible user classes |
| `GetCodeCoverageInfo(area)` | `Json` | Coverage filtered by `[coverage(area=...)]` metadata |

When code coverage is disabled, the method returns an empty JSON object.
Coverage skip metadata can be applied to methods through
`[coverage(skip=true)]`.

### 7.2 `CompareImages`

```xrs
Json arguments = '{
    "expectedImage":{"name":"GameData/Images/expected.png"},
    "runtimeImage":{"name":"runtime.png"},
    "totalErrorTolerance":5.0,
    "colorShiftTolerance":5
}';

bool matches = Runtime::Test.CompareImages(arguments);
```

The argument is one `Json` value. Required data includes expected and runtime
image names plus the two tolerances. Optional data includes:

- per-image `clip` objects with `x`, `y`, `width`, and `height`;
- `diffImage`;
- `diffPixelColor`.

File availability and image comparison support remain target/runtime
concerns.

## 8. Built-in type members

### 8.1 `string`

| Member | Returns | Notes |
|---|---|---|
| `Length` | `int` | Property, no parentheses |
| `Contains(value)` | `bool` | Substring test |
| `EndsWith(value)` | `bool` | Suffix test |
| `StartsWith(value)` | `bool` | Prefix test |
| `IndexOf(value)` | `int` | First index or runtime not-found value |
| `IndexOf(value, startIndex)` | `int` | Search from index |
| `LastIndexOf(value)` | `int` | Last index |
| `LastIndexOf(value, finalIndex)` | `int` | Reverse search from index |
| `Replace(oldValue, newValue)` | `string` | Returns a replaced string |
| `Split(delimiters)` | `List<string>` | Treats every character in `delimiters` as a separator |
| `Substring(startIndex)` | `string` | Suffix from index |
| `Substring(startIndex, length)` | `string` | Fixed-length substring |
| `ToLowerInvariant()` | `string` | Lowercase |
| `ToUpperInvariant()` | `string` | Uppercase |
| `Trim()` | `string` | Trim both ends |
| `TrimStart()` | `string` | Trim start |
| `TrimEnd()` | `string` | Trim end |
| `[index]` | `string` | One-character string |

`Split("::")` splits on the `:` character, not on the complete two-character
token.

### 8.2 `List<T>`

| Member | Returns | Notes |
|---|---|---|
| `Count` | `int` | Property |
| `Distinct()` | `List<T>` | New list of distinct values |
| `Add(value)` | `void` | Append |
| `AddIfUnique(value)` | `void` | Append only when absent |
| `AddRange(list)` | `void` | Append compatible list |
| `Clear()` | `void` | Remove all items |
| `Contains(value)` | `bool` | Membership |
| `IndexOf(value)` | `int` | First index |
| `IndexOf(value, fromIndex)` | `int` | First index from position |
| `Insert(index, value)` | `void` | Insert at index |
| `LastIndexOf(value)` | `int` | Last index |
| `LastIndexOf(value, fromIndex)` | `int` | Last index from position |
| `Remove(value)` | `bool` | Remove first matching item |
| `RemoveAt(index)` | `void` | Remove by index |
| `Sort()` | `void` | Sort in place; element type must support comparison |
| `Reverse()` | `void` | Reverse in place |
| `ToMString()` | `string` | Comma-separated runtime field representation |
| `Clone()` | `List<T>` | Clone the list and its values |
| `[index]` | `T` | Get item |

### 8.3 `Dictionary<K,V>`

| Member | Returns | Notes |
|---|---|---|
| `Count` | `int` | Property |
| `Set(key, value)` | `void` | Insert or replace |
| `Clear()` | `void` | Remove all entries |
| `ContainsKey(key)` | `bool` | Key membership |
| `Remove(key)` | `bool` | Remove key |
| `Keys` | `List<K>` | Property |
| `Values` | `List<V>` | Property |
| `Union(other)` | `Dictionary<K,V>` | Merge compatible entries into the receiver and return it |
| `Clone()` | `Dictionary<K,V>` | Clone keys and values |
| `ToDString()` | `string` | Runtime dictionary-field representation |
| `[key]` | `V` | Get value |

Use `Set`; there is no dictionary `Add` method.

```xrs
Dictionary<string,string> values;
values.Set("key", "value");

if (values.ContainsKey("key"))
{
    string value = values["key"];
}
```

### 8.4 `Json`

| Member | Returns | Notes |
|---|---|---|
| `ToString()` | `string` | Serialize |
| `GetType(jpath)` | `string` | JSON node kind |
| `GetValueType(jpath)` | `string` | Lowercase scalar type |
| `GetValue(jpath)` | `string` | Scalar text; assignment may convert it |
| `GetSize()` | `int` | Root size |
| `GetObject(jpath)` | `Json` | Existing object only |
| `GetArray(jpath)` | `Json` | Existing array only |
| `Exists(jpath)` | `bool` | Path existence |
| `GetArrayLength(jpath)` | `int` | Existing array length |
| `SetValue(jpath, value)` | `void` | Preserve existing scalar type |
| `SetValue(jpath, value, type)` | `void` | Set with explicit type |
| `AddObject(jpath)` | `void` | Add object at path/default name behavior |
| `AddObject(jpath, name)` | `void` | Add named object |
| `SetObject(jpath, value)` | `void` | Replace object with `Json` |
| `SetArray(jpath, value)` | `void` | Value is `Json` array or compatible `List` |
| `JsonArrayToList(jpath)` | `List<string>` | Convert scalar array values to strings |
| `AddArray(jpath)` | `void` | Add array at path/default name behavior |
| `AddArray(jpath, name)` | `void` | Add named array |
| `AddValue(jpath)` | `void` | Add default string value |
| `AddValue(jpath, name)` | `void` | Add named default string value |
| `AddValue(jpath, name, type)` | `void` | Add named typed default |
| `Rem(jpath)` | `void` | Remove path |
| `GetChildren(jpath)` | `List<string>` | Child property names |

Supported explicit scalar type labels are:

- `integer`
- `float`
- `boolean`
- `string`
- `null`
- `undefined`

Example:

```xrs
Json data = '{"items":[]}';
data.AddObject("$", "metadata");
data.AddValue("$.metadata", "count", "integer");
data.SetValue("$.metadata.count", 1, "integer");

if (data.Exists("$.metadata"))
{
    Json metadata = data.GetObject("$.metadata");
}
```

`GetObject` and `GetArray` require the selected path to exist with the expected
kind. They do not create missing values.

### 8.5 `vector2`

| Member | Returns | Notes |
|---|---|---|
| `x`, `y` | `double` | Components |
| `Length()` | `double` | Magnitude |
| `Length2()` | `double` | Squared magnitude |
| `Normalize()` | `void` | Normalize receiver in place |
| `Lerp(from, to, t)` | `void` | Write interpolation into receiver |
| `Slerp(from, to, t)` | `void` | Write spherical interpolation into receiver |
| `ToString()` | `string` | Space-separated components |

Operators:

- `+` and `-` with `vector2`
- `*` and `/` with `int` or `double`
- `*` with `vector2` returns the dot product

### 8.6 `vector3`

| Member | Returns | Notes |
|---|---|---|
| `x`, `y`, `z` | `double` | Components |
| `Distance(other)` | `double` | Distance to another vector |
| `Length()` | `double` | Magnitude |
| `Length2()` | `double` | Squared magnitude |
| `Normalize()` | `void` | Normalize receiver in place |
| `Lerp(from, to, t)` | `void` | Write interpolation into receiver |
| `Slerp(from, to, t)` | `void` | Write spherical interpolation into receiver |
| `ToString()` | `string` | Space-separated components |

Operators:

- `+` and `-` with `vector3`
- `*` and `/` with `int` or `double`
- `*` with `vector3` returns the dot product
- `^` with `vector3` returns the cross product
- `*` with `matrix` transforms the vector using that implementation's
  vector/matrix convention

### 8.7 `vector4`

| Member | Returns | Notes |
|---|---|---|
| `x`, `y`, `z`, `w` | `double` | Components |
| `Lerp(from, to, t)` | `void` | Write interpolation into receiver |
| `Slerp(from, to, t)` | `void` | Write spherical interpolation into receiver |
| `ToString()` | `string` | Space-separated components |

Operators:

- `+` and `-` with `vector4`
- `*` and `/` with `int` or `double`

The audited wrapper does not expose `Length`, `Normalize`, or a vector4 dot
method.

### 8.8 `matrix`

Every method below is an instance method. Factory-like methods mutate the
receiver and return `void`.

| Member | Returns | Notes |
|---|---|---|
| `Identity()` | `void` | Set identity |
| `Zero()` | `void` | Set all components to zero |
| `RotationX(angle)` | `void` | Set X rotation |
| `RotationY(angle)` | `void` | Set Y rotation |
| `RotationZ(angle)` | `void` | Set Z rotation |
| `RotationAxisAngle(axis, angle)` | `void` | Set axis-angle rotation |
| `Invert()` | `void` | Invert receiver |
| `GetPosition()` | `vector3` | Translation |
| `GetAt()` | `vector3` | At/forward vector |
| `GetUp()` | `vector3` | Up vector |
| `GetRight()` | `vector3` | Right vector |
| `GetScale()` | `vector3` | Scale |
| `GetRotation()` | `quaternion` | Rotation |
| `TransformPosition(value)` | `vector3` | Transform position; mutates and returns supplied vector value |
| `TransformVector(value)` | `vector3` | Transform direction; mutates and returns supplied vector value |
| `Scale(value)` | `void` | Set scale from `vector3` |
| `Translation(value)` | `void` | Set translation matrix from `vector3` |
| `Rotation(value)` | `void` | Set rotation from `quaternion` |
| `Transform(position, rotation, scale)` | `void` | Set complete transform |
| `Swaplhrh()` | `void` | Convert handedness in place |
| `m11`, `m12`, `m13`, `m14` | `double` | First component row |
| `m21`, `m22`, `m23`, `m24` | `double` | Second component row |
| `m31`, `m32`, `m33`, `m34` | `double` | Third component row |
| `m41`, `m42`, `m43`, `m44` | `double` | Fourth component row |
| `ToString()` | `string` | Space-separated matrix |

Operators:

- `matrix * matrix`
- `matrix * vector3`

```xrs
matrix transform;
transform.Identity();
vector3 translation = {1, 2, 3};
transform.Translation(translation);
```

Do not use `matrix.Identity()` as a static constructor.

### 8.9 `quaternion`

| Member | Returns | Notes |
|---|---|---|
| `x`, `y`, `z`, `w` | `double` | Components |
| `Lerp(from, to, t)` | `void` | Write interpolation into receiver |
| `Slerp(from, to, t)` | `void` | Write spherical interpolation into receiver |
| `ToEuler(order)` | `vector3` | Convert with exact runtime rotation-order name |
| `ToString()` | `string` | Space-separated components |

Quaternion multiplication uses `*`.

The audited wrapper does not expose `Identity()` or `FromAxisAngle()`. Use a
verified literal/string, an existing quaternion value, or a matrix conversion
demonstrated by the target project.

### 8.10 Numeric members

| Type | Member | Returns | Notes |
|---|---|---|---|
| `double` | `IsZero()` | `bool` | Uses runtime default epsilon |
| `double` | `IsZero(epsilon)` | `bool` | Absolute epsilon comparison |
| `double` | `ToString()` | `string` | Invariant runtime representation |
| `int` | `ToString()` | `string` | Integer representation |

`int` does not expose `IsZero()` in the audited wrapper.

### 8.11 `Exception`

An exception variable declared by `catch (Exception e)` exposes lowercase,
property-style members:

| Member | Returns | Notes |
|---|---|---|
| `type` | `string` | Runtime exception type |
| `message` | `string` | Exception message |
| `line` | `int` | XRS source line |
| `file` | `string` | XRS source file |

```xrs
catch (Exception e)
{
    Runtime::Environment.Print(
        e.type + ": " + e.message + " at " + e.file
    );
}
```

## 9. Async calls

`wait` is a language statement, not a runtime API method:

```xrs
private async void WaitUntilFinished()
{
    wait(running);
}
```

It suspends while the condition is true and resumes when false.

Schedule the method through:

```xrs
Runtime::Environment.StartAsync(WaitUntilFinished());
```

An XML command cannot directly execute an async XRS method in the audited
runtime. Expose a synchronous public method that schedules the async method:

```xrs
public void StartWork()
{
    Runtime::Environment.StartAsync(DoWork());
}

private async void DoWork()
{
    wait(!Runtime::Scene.ExistsNode("verifiedNode"));
}
```

## 10. API validation checklist

Before emitting an XRS API call:

1. Match method and member casing exactly.
2. Confirm the API exists in this 5.3.0 reference.
3. Distinguish properties such as `List.Count`, `Dictionary.Count`,
   `string.Length`, `Keys`, `Values`, `PI`, and `E` from methods such as
   `vector2.Length()` and `vector3.Length()`.
4. Check whether the method mutates its receiver or returns a new value.
5. Use `Dictionary.Set`, never `Dictionary.Add`.
6. Use matrix methods on an instance.
7. Use vector operators for scalar, dot, and cross products.
8. Do not use nonexistent quaternion factories.
9. Pass only strings to `Runtime::Command` named arguments.
10. Check the target/runtime behavior of the underlying FT command.
11. Treat scene functions, node fields, module fields, and plugin APIs as
    project-specific surfaces.
12. Validate the final script with the exact framework and target runtime.
