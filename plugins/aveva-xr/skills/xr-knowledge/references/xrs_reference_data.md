# XRS reference data and provenance

This reference defines the evidence contract for XRS knowledge in this skill.
Use it before making an exact syntax, API, type, reflection, or target-support
claim.

## Audited snapshot

| Item | Value |
|---|---|
| XR Framework release line | `5.3.x` |
| Source branch at audit | `release/5.3.0` |
| Source revision | `a0026903ec6745e10d0f32c35d4a91a187f747e3` |
| Audit date | `2026-08-31` |
| Knowledge implementation date | `2026-09-18` |
| Runtime execution validation | Not performed |

During implementation, the shared local framework checkout was observed first
on `develop` at `501500093007112bc82ce7d9ed75e18dbf6dde75` and finally on
`release/5.3.0` at `2e6e3df58c2f1bc1c41422386cac1ae14e53e9f6`. Path-level Git
diffs found no changes from the audited revision in:

- `code/shared/shared.xrs`
- `modules/xrsScript_test/GameData/Logic`
- `modules/xrsUnitTests/GameData/Logic`
- `modules/xrmodules/GameData/Logic/Modules/UnitTestModule`

This confirms source equivalence for those inspected paths, not compatibility
with every other framework subsystem or target.

## Evidence precedence

Use evidence in this order:

1. Exact installed target runtime and bundle matching
   `Framework.currentVersion`.
2. Version-matched XRS compiler, runtime registration, and type-dispatch
   source.
3. Version-matched active XRS tests.
4. Version-matched active module and project examples.
5. Official AVEVA XR documentation for the same version.
6. These local references when their version matches.

Legacy source and examples are supplementary only. Familiar C# behavior is
never evidence for XRS.

If two authoritative sources disagree, report the disagreement and the
framework/target involved. Do not silently choose the behavior that looks most
like C#.

## Reference routing

| Question | Reference |
|---|---|
| Is this XRS syntax legal? | [xrs_grammar.md](xrs_grammar.md) |
| Which runtime or built-in method exists? | [xrs_runtime_api.md](xrs_runtime_api.md) |
| How should a feature, ScriptObject, async flow, JSON operation, or unit test be structured? | [xrs_info.md](xrs_info.md) |
| How does XRS connect to FT XML? | [xml_scene.md](xml_scene.md) and [xml_grammar.md](xml_grammar.md) |

## Source map

Paths below are relative to the XR Framework repository.

### Lexer and parser

| Source | Authority |
|---|---|
| `code/shared/shared.xrs/parser/XRSTokenizer.cs` | Character classes, comments, quoted strings, and numeric tokenization |
| `code/shared/shared.xrs/parser/TokenParser.cs` | Compound comparison/logical tokens and `::` name merging |
| `code/shared/shared.xrs/compiler/Runtime.cs` | File/class/member parsing, modifiers, type parsing, local statement registration, expression execution, and precedence integration |
| `code/shared/shared.xrs/compiler/FTCell.cs` | Operator validity and precedence |
| `code/shared/shared.xrs/compiler/Method.cs` | Method body analysis, try/catch/finally ranges, and attributes |

### Statements

| Source | Authority |
|---|---|
| `code/shared/shared.xrs/functions/IfStatement.cs` | `if`, `else if`, and `else` |
| `code/shared/shared.xrs/functions/WhileStatement.cs` | `while` |
| `code/shared/shared.xrs/functions/ForStatement.cs` | `for` |
| `code/shared/shared.xrs/functions/ForeachStatement.cs` | `foreach` |
| `code/shared/shared.xrs/functions/ReturnStatement.cs` | `return` |
| `code/shared/shared.xrs/compiler/FTResult.cs` | `break`, `continue`, and `wait` |
| `code/shared/shared.xrs/functions/TryStatement.cs` | `try`, `catch`, `finally`, and `throw` |
| `code/shared/shared.xrs/functions/TypesFunctions.cs` | Method-local declarations |

### Classes, inheritance, and XML exposure

| Source | Authority |
|---|---|
| `code/shared/shared.xrs/compiler/Class.cs` | Single inheritance, virtual/override replacement, fields, methods, and class attributes |
| `code/shared/shared.xrs/compiler/Method.cs` | Method metadata and attributes |
| `code/shared/shared.xrs/compiler/Variable.cs` | Field metadata and initialization |
| `code/shared/shared.xrs/nodes/ScriptClass.cs` | Public static field/method exposure |
| `code/shared/shared.xrs/nodes/ScriptObject.cs` | Public instance field/method exposure and zero-argument constructor invocation |
| `code/shared/shared.xrs/nodes/SScriptMethod.cs` | Scene method field execution |
| `code/shared/shared.xrs/nodes/SScriptVariable.cs` | Scene variable field exposure |

### Runtime namespaces

| Source | Authority |
|---|---|
| `code/shared/shared.xrs/nodes/XrsManager.cs` | Fixed `Runtime::*` registration names |
| `code/shared/shared.xrs/functions/RuntimeSceneFunctions.cs` | `Runtime::Scene` behavior |
| `code/shared/shared.xrs/functions/RuntimeEnvironmentFunctions.cs` | `Runtime::Environment` behavior |
| `code/shared/shared.xrs/functions/RuntimeMathFunctions.cs` | `Runtime::Math` behavior |
| `code/shared/shared.xrs/functions/CommandCmdFunction.cs` | `Runtime::Command` bridge |
| `code/shared/shared.xrs/functions/RuntimeReflectionFunctions.cs` | `Runtime::Reflection` behavior |
| `code/shared/shared.xrs/functions/RuntimeTestFunctions.cs` | `Runtime::Test` behavior |

### Built-in types

The `ExecuteClassMethod` switch in each wrapper is the exact case-sensitive
member inventory:

- `FTValueString.cs`
- `FTValueList.cs`
- `FTValueDictionary.cs`
- `FTValueJson.cs`
- `FTValueVector2.cs`
- `FTValueVector3.cs`
- `FTValueVector4.cs`
- `FTValueMatrix.cs`
- `FTValueQuaternion.cs`
- `FTValueDouble.cs`
- `FTValueInt.cs`
- `FTValueException.cs`

Operator behavior comes from each wrapper's `MergeWith` implementation.

## Authoritative test corpus

Use tests as executable usage evidence after source registration and dispatch:

| Area | Location |
|---|---|
| Language statements and keywords | `modules/xrsScript_test/GameData/Logic/Statements`, `.../Keywords` |
| Runtime namespaces | `modules/xrsScript_test/GameData/Logic/PredefinedClasses` |
| Scalar and structured value types | `modules/xrsScript_test/GameData/Logic/ValueTypes` |
| Collections and JSON | `modules/xrsScript_test/GameData/Logic/ReferenceTypes` |
| Active application tests | `modules/xrsUnitTests/GameData/Logic` |
| Attribute/reflection test runner | `modules/xrmodules/GameData/Logic/Modules/UnitTestModule` |

A test proves the demonstrated form for that source revision. It does not make
project identifiers, target configuration, assets, or module setup universal.

## Registration invariants

These counts make accidental omissions detectable for the audited revision.
They count names in the registration or dispatch source, including properties.

| Surface | Expected members |
|---|---:|
| Runtime namespaces | 6 |
| `Runtime::Scene` | 11 |
| `Runtime::Environment` | 7 |
| `Runtime::Math` | 22 |
| `Runtime::Command` | 25 |
| `Runtime::Reflection` | 10 |
| `Runtime::Test` | 2 |
| `string` dispatcher | 14 |
| `List<T>` dispatcher | 16 |
| `Dictionary<K,V>` dispatcher | 10 |
| `Json` dispatcher | 18 |
| `vector2` dispatcher | 8 |
| `vector3` dispatcher | 10 |
| `vector4` dispatcher | 7 |
| `matrix` dispatcher | 37 |
| `quaternion` dispatcher | 8 |
| `double` dispatcher | 2 |
| `int` dispatcher | 1 |
| `Exception` dispatcher | 4 |

The matrix count includes its sixteen component fields and `ToString`.

## Exact lookup workflow

When checking an XRS call:

1. Identify whether the receiver is a fixed `Runtime::*` class, a built-in
   value, a ScriptClass, a ScriptObject, a runtime node, or an FT field.
2. For a fixed runtime class, find the exact registration in `XrsManager`.
3. For a built-in value, find the exact case-sensitive
   `ExecuteClassMethod` case.
4. Read the implementation to determine argument count, accepted types,
   mutation, and return type.
5. Read `MergeWith` for operators.
6. Find a matching active test when one exists.
7. For ScriptClass and ScriptObject members, inspect the included XRS source.
8. For node and FT-field members, inspect the exact node catalog, module
   manifest, plugin, or target source.
9. Confirm target behavior with the exact runtime.

Do not infer a lowercase alias, overload, static factory, property, or return
value that is not implemented.

## Key semantic rules

### Casing

All XRS identifiers, runtime members, built-in members, attribute names, and
type names are case-sensitive.

Examples:

- `Json`, not `json`
- `Normalize()`, not `normalize()`
- `Ceiling()`, not `Ceil()`
- `Dictionary.Set()`, not `Dictionary.Add()`

### Mutation versus return

Several structured methods mutate their receiver and return `void`:

- vector `Normalize`, `Lerp`, and `Slerp`
- matrix setup and conversion methods
- quaternion `Lerp` and `Slerp`
- collection mutation
- JSON mutation

Do not assign the result of a void mutator.

### Properties versus methods

The following audited members are used without parentheses:

- `Runtime::Math.PI`
- `Runtime::Math.E`
- `string.Length`
- `List.Count`
- `Dictionary.Count`
- `Dictionary.Keys`
- `Dictionary.Values`
- vector and quaternion components
- matrix components

### Dynamic surfaces

These surfaces cannot be captured by a fixed global API table:

- scene `SFunction` fields;
- node fields and methods;
- module-generated fields;
- plugin nodes and fields;
- user ScriptClass and ScriptObject fields/methods;
- reflection attribute names and parameters interpreted by project code.

Inspect the exact project and bundle before emitting them.

## Known limitations and traps

- XRS is not C#. Unsupported C# syntax can tokenize partially and fail later.
- Scientific notation is not recognized as one numeric token.
- `&&` and `||` share the lowest precedence group; parenthesize mixed logic.
- Prefix increment/decrement is unsupported.
- Scalar locals require initialization.
- General object construction is unsupported.
- A constructor can be parsed with parameters, but ScriptObject creation calls
  only the zero-argument constructor.
- Method-local collection type lookup differs from class field type parsing;
  JSON collection combinations are not a safe assumption.
- `Json.GetObject` and `GetArray` require existing values of the expected kind.
- `Json` cloning aliases the wrapper; serialize and import when independence is
  required.
- `Runtime::Command` accepts named arguments whose evaluated values must be
  strings.
- `Runtime::Scene.ExecuteSFunction` accepts zero or one value, not variadic
  arguments.
- `Runtime::Reflection.GetAttributesForMethod` expects a scene
  `SScriptMethod` field name.
- Shared registration does not guarantee that the underlying command or
  service works on every target.
- XML cannot directly execute an async XRS method in the audited runtime.

## Maintenance procedure

When updating XRS knowledge for a new framework revision:

1. Record the framework release, branch, and full source revision.
2. Diff every source path listed in this reference.
3. Recount registration and dispatch invariants.
4. Inspect changed argument parsing, mutation, return, and platform behavior.
5. Run or inspect the matching active test corpus.
6. Update [xrs_grammar.md](xrs_grammar.md),
   [xrs_runtime_api.md](xrs_runtime_api.md), and
   [xrs_info.md](xrs_info.md) together.
7. Run agent-facing generation tests that cover syntax, runtime APIs,
   ScriptObject integration, async behavior, JSON/collections, and unit tests.
8. Validate with XR Studio and the exact target runtime when available.

Do not update the reported version solely from branch name, timestamps, or an
installed bundle directory.
