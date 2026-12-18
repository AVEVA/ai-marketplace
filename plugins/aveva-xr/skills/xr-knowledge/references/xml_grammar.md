# FT XML operational grammar

This reference describes the XR Framework 5.3.x `<ft>` language implemented by
the runtime parser. It is an operational grammar, not an XSD: the runtime uses
manual parsing, reflection, node factories, module manifests, and XRS metadata.

Use [xml_reference_data.md](xml_reference_data.md) and the bundled JSON
snapshots for exact node and field lookup.

## Contents

1. Document grammar
2. Casing and placement
3. Parser constructs
4. Runtime nodes and dynamic exceptions
5. Command and Coroutine grammar
6. Value and expression grammar
7. Validation boundaries

## 1. Document grammar

```ebnf
FTDocument       = XMLDeclaration?, FTRoot ;
FTRoot           = "<ft", FTAttribute*, ( "/>" | ">", FTItem*, "</ft>" ) ;
FTItem           = ParserConstruct
                 | RuntimeNode
                 | CommandNode
                 | CoroutineNode
                 | XMLComment
                 | ProcessingInstruction
                 | Text ;

RuntimeNode      = "<", RuntimeNodeName, NodeAttribute*,
                   ( "/>" | ">", FTItem*, "</", RuntimeNodeName, ">" ) ;
CommandNode      = "<", CommandTag, CommandAttribute*,
                   ( "/>" | ">", CommandStatement*, "</", CommandTag, ">" ) ;
CoroutineNode    = "<", CoroutineTag, CommandAttribute*,
                   ( "/>" | ">", CoroutineItem*, "</", CoroutineTag, ">" ) ;

CommandTag       = "Command" | "command" ;
CoroutineTag     = "Coroutine" | "coroutine" ;
CommandStatement = SimpleStatement | BlockStatement ;
CoroutineItem    = CommandStatement | WaitStatement | GotoStatement
                 | LabelStatement ;
```

`FTAttribute`, `NodeAttribute`, and statement attributes use ordinary
well-formed XML attribute syntax. The semantic rules below determine which
names and values are legal.

The root name is exactly lowercase `ft`. The common `type="script"` or
`type="graphiccontext"` and `version="1"` attributes are conventional metadata;
the 5.3.x parser does not generally validate the root version.

Comments, processing instructions, and generic text nodes are skipped by
normal traversal. A structured node may explicitly consume its own text or
children, so this is not permission to place arbitrary text under every node.

## 2. Casing and placement

- The root `ft` is case-sensitive.
- Parser constructs in the next section are exact lowercase names except for the
  documented aliases `module` or `Module`, `command` or `Command`, and
  `coroutine` or `Coroutine`.
- A runtime node tag is normalized by uppercasing only its first character.
  `camera` and `Camera` map to `Camera`; `CAMERA` does not.
- Child statement tags in `Command` and `Coroutine` are exact lowercase names.
- Attribute names are case-sensitive.
- A `.` in an authored runtime field attribute is converted to the runtime's
  nested-field separator before field lookup.
- Every non-context runtime node requires a context parent; the runtime throws
  when one is parsed at the FT root. Do not use a grouping-looking node to
  bypass the target-specific context model.
- Duplicate node handling is type-specific. Do not rely on replacement:
  ordinary duplicates fail, while a few structured types have special
  behavior.

## 3. Parser constructs

The table is the compact static contract. `?` means optional.

| Element | Attributes | Semantics |
|---|---|---|
| `ft` | `type?`, `version?` | Exact document root. |
| `private` | none | Parses enclosed declarations as private. |
| `namespace` | `name` | Applies an XML namespace. Nested different namespaces are invalid. |
| `include` | `name`, `mandatory?` | Includes only `.xml` or `.xrs` from the logic path. `mandatory` defaults to `true`; cyclic includes fail. |
| `define` | `variable` or fallback `name`; `type?`, `value?`, `overwrite?`, `resolve?` | Parse-time define. Use `name` for new content, but `variable` takes precedence when both exist. `type` defaults to `sstring`. Supported scalar families are `sstring`, `sbool`, `sfloat`, `svec2`, `svec3`, `sint`, `svec4`, and `senum:*`; structured forms are `mdstring` and `config`. |
| `deftemplate` | `name` plus template-specific declaration data | Declares a reusable XML template. |
| `usetemplate` | `name` plus template parameters | Expands a declared template. Extra attributes are valid only when they match that template's parameters. |
| `defmodule` | `name` plus manifest declaration data | Declares a module definition. Its children and fields come from the exact module manifest. |
| `module`, `Module` | `name`, `moduleType`; `version?`, `pak?`, manifest-defined attributes | Instantiates `GameData/Modules/<moduleType>/manifest.xml`. |
| `ifdef` | `name` | Parses children when the define exists. |
| `ifndef` | `name` | Parses children when the define does not exist. |
| `if` | `condition` | Parse-time conditional block. Do not confuse it with a command DSL `if`. |
| `setdefault` | field-default attributes | Applies dynamic defaults to following runtime nodes. Every attribute must name a valid field for affected nodes. |
| `plugin` | `file`; `signature?` | Loads a desktop/Neko plugin. This construct is compiled out for NX builds. |
| `route` | `from`, `to`; `value?`, `condition?`, `resolve?` | Defers creation until the parser's linking pass. `resolve` defaults to `true`. |
| `delroute` | `from`, `to` | Removes a matching parser route; absence is fatal. |
| `patch` | `name`; `postLink?`; writable target fields | Updates an existing named node. It may be deferred; `postLink="true"` reapplies after linking. |
| `share` | `field`; `direction?`, `statezero?`, `refreshTime?`, `tolerance?` | Shares a field. Defaults are `inout`, `true`, `-1`, and `-1`. |
| `delshare` | `field` | Removes an existing share. |
| `stream` | `field`, `direction` | Creates a UDP stream. Both attributes are mandatory at runtime. |

An `mdstring` define contains `set` children with mandatory `key`; each `set`
contains `item` children with mandatory `key` and `value`. A `config` define
contains nested `struct name="..."` and `item name="..." value="..."`.

`plugin.signature`, when used, must follow the exact runtime/plugin packaging
contract. Do not invent a signature value.

## 4. Runtime nodes and dynamic exceptions

For an ordinary runtime node:

1. Resolve its canonical type in
   [xml_node_types.json](xml_node_types.json).
2. Merge inherited fields from `NodeBase` to the derived type.
3. Emit only writable attributes.
4. Include all mandatory fields and exact literal enum values.
5. Check target and plugin availability.
6. Use child nodes only where the selected runtime type and context support
   them.

Only verified runtime context types may appear as root-level runtime nodes.
When the containing context is unknown, provide a fragment for insertion under
an existing verified context; do not wrap it in a guessed context or imply that
it is a complete FT document.

The following require additional evidence:

### ScriptObject

`class` is mandatory and names an included XRS class, normally
`Namespace::Class`. Extra XML attributes are not arbitrary: they override
public fields exposed by that exact XRS class. Validate the included `.xrs`
file, class name, public field type, and invoked public methods.

### Module

`moduleType` selects a module manifest. The parser creates dynamic
configuration, input, and output fields from that manifest. Inspect the
version-matched bundle and manifest before emitting any additional attribute.
Module version comparison in the 5.3.x runtime uses only the first three
numeric components.

### patch

`name` identifies an existing node. Every other non-control attribute must be a
writable field on that concrete node after inheritance and dynamic XRS/module
fields are considered.

### Plugin nodes

Unknown node types may fall back to desktop plugins, but NX has no equivalent
fallback. Only emit a plugin node after inspecting the exact plugin and target
bundle.

## 5. Command and Coroutine grammar

### Containers

`Command` and `Coroutine` require `name`.

Optional container attributes:

- `returnType`, default `void`; a non-void command exposes `.returnValue`.
- `args`, a comma-separated list of `argumentName=fieldType`.

Without `args`, an incoming comma-separated value is available as `%0%`,
`%1%`, and so on. With named arguments, use `%argumentName%`. A direct
string-style invocation can safely supply zero or one named argument;
multi-argument command calls must use `<execute command="...">` with named
attributes matching the callee's declared arguments.

Most statements accept an optional generic `condition` execution guard.
Exceptions are:

- statement `if`, whose `condition` controls its block;
- `createroute.condition`, which becomes the created route's condition.

An empty generic condition evaluates as true.

### Statements

`both` means `Command` and `Coroutine`. `wait`, `goto`, and `label` are only
valid coroutine control flow even though the parser can recognize `wait` and
`goto` in a plain command.

| Keyword | Allowed | Required attributes | Optional attributes and constraints |
|---|---|---|---|
| `changecontext`, `addcontext`, `delcontext` | both | `context` | No children. |
| `setfield` | both | `name` or alias `field` | `value=""`, `op`. `op=add` or `remove` applies to `MString`; `op=noresolve` imports raw text. A target ending in `.execute` invokes a command by string value. |
| `execute` | both | `command` or `script` | `command` wins if both exist. `value` is a single-argument fallback. Command calls use callee argument names; script calls use public XRS method parameters. `resolve` defaults to `true` for script calls; async XRS methods are rejected here. |
| `fluid` | both | `name`, `action` | Raw values; `action` is `start`, `stop`, or `pause`. Not implemented on NX. |
| `setrenderpriority` | both | `type`, `name`, `priority` | `type` is `mesh`, `particles`, `sky`, or `human`. |
| `setskyparam` | both | `name`, `paramName`, `value` | Desktop only; `value` is a float. |
| `meshchangetexture` | both | `mesh`, `oldtexture`, `newtexture` | Raw values; desktop only. |
| `waterdrop` | both | `texture`, `u`, `v` | Raw values; `u` and `v` are floats; desktop only. |
| `launch` | both | `file` | External launch is disabled or unsupported in current runtime paths. |
| `exit` | both | none | No children. |
| `break` | both | none | Stops the containing loop; at top level stops remaining statements; in a wait body ends the wait. |
| `return` | both | none | `value?`. A non-void command must return one value; a void command must not. |
| `debug` | both | none | `text?`; desktop OSD only. |
| `log` | both | none | `text?`, `level?`; `error` and `fatal` are special, other values log as info. |
| `assert` | both | none | `text?`; logs fatal when executed but does not itself return or break. |
| `if` | both | `condition` | Block children. The first matching nested `else` is used for the false branch. |
| `else` | inside `if` | none | `condition?` implements an else-if branch. Invalid outside an `if`. |
| `writefile` | both | `input`, `output`, `type` | `type` is `template` or `binary`; paths must remain inside the working directory. |
| `writefield`, `readfield` | both | `field`, `file` | `path?` is target-dependent. Paths must remain inside the working directory. |
| `setalias` | both | `alias`, `node` | No children. |
| `local` | both | `name` | `type="sstring"`, `value?`. The local name must be unique in the command. |
| `setlocal` | both | `name` | `value?`. The local must already exist. |
| `while` | both | none | `condition?`, block children. Missing condition creates an unbounded loop. `wait` is not honored inside the block. |
| `for` | both | `name`, `value`, `increment` | `condition?`, block children. The integer condition is checked before each iteration. Missing condition creates an unbounded loop. |
| `setmatrix` | both | `name`, `op` | Ops: `identity`; `rotationx/y/z`; `yawpitchroll`; `scale`; `translation`; `compose` with `matrix1,matrix2`; `transform` with `value`; `rotation` with quaternion `value`. |
| `setvector` | both | `name`, `op` | Only `op="transform"` with `matrix` and `vector`. |
| `createnode` | both | `name`, `nodeType` | Remaining attributes are fields of `nodeType`; check `canCreateAtRuntime`. Dynamic values resolve only when the complete value is `[R...]`. |
| `deletenode` | both | `name` | No children. |
| `createroute` | both | `from`, `to` | `value?`, `condition?`. Values resolve only when the complete value is `[R...]`. |
| `delroute` | both | `from`, `to` | Values resolve only when the complete value is `[R...]`. |
| `createshare` | both | `field` | `direction="inout"`, `statezero="true"`, `refreshTime="-1"`, `tolerance="-1"`. Direction is case-insensitive `IN`, `OUT`, or `INOUT`. |
| `deleteshare` | both | `field` | The field must already be shared. |
| `set` | both | `name` | `value=""`, `resolve="true"`. A dotted name targets a real field; another name targets an existing local. |
| `copy` | both | `name`, `field` | Copies source `field` to a target field or local selected by the dotted-name rule. |
| `modify` | both | `name`, `op` | `value=""`. Valid operations depend on the concrete field type. |
| `texturetobinary` | both | `name`, `texture` | `encoding="png"` (`png`, `jpeg`, `bmp`, `gif`), `quality` from `0` through `100`. |
| `binarytotexture` | both | `name`, `texture` | Source must be `SBinary`; target must be `Texture2D`. |
| `wait` | Coroutine | none | `condition?`, block children. It waits while the condition is true; a missing condition waits indefinitely. |
| `goto` | Coroutine | `label` | The label must exist at the coroutine top level. |
| `label` | Coroutine | `name` | Parser-only marker. Keep labels top-level and unique. |
| `matrixinit` | neither | none | Parseable but unimplemented. MUST NOT be emitted. |

`wait` nested inside `if`, `while`, or `for` is parsed but not honored. Nested
labels have unsafe program-counter behavior. Keep coroutine `wait`, `goto`, and
`label` at the top level.

## 6. Value and expression grammar

Resolution has distinct phases. Do not assume every field import evaluates an
expression.

### Parse-time FT substitutions

Every attribute passes through these substitutions in order:

1. `NAMESPACE::` uses the active XML namespace.
2. `%module.X%` uses the current module instantiation attribute.
3. `%parameter%` uses a `usetemplate` parameter.
4. `@def:NAME@` replaces a plain define.
5. A limited pure-define `[@def:...]` chain may be pre-resolved.

If an attribute contains `[@`, the plain `@def:...@` pre-pass is skipped.
Nested define pre-resolution is only a fast path and does not reliably accept
named command placeholders. Leave complex mixed expressions to runtime
resolution.

### Runtime references

```ebnf
AtReference      = "@", ReferenceName, "@" ;
BracketReference = "[@", ReferenceName, "]" ;
```

`ReferenceName` may identify:

- `NODE.FIELD`
- a field export command suffix
- `def:ID`
- `lang:ID`
- `exists:NODE` or `exists:NODE.FIELD`
- `fileExists:path`
- `pluginExists:name[:version[+|-]]` on desktop
- `enumerateNodes:...`
- `enumerateGroups:...`
- `enumerateFields:...`
- a bare define name

Command arguments and locals support `%name%`; they can participate in
references such as `@%name%@` or `[@%name%.x]`.

### Conditions and ternaries

- `[?CONDITION]` returns `true` or `false`.
- `[?CONDITION,TRUE_VALUE,FALSE_VALUE]` selects a value.
- Comparisons: `==`, `!=`, `>=`, `>`, `<=`, `<`.
- Boolean literals: `true`, `false`, `!true`, `!false`.
- `^` is AND and `+` is OR.

There are no parentheses or mixed-precedence rules for conditions. If `^`
appears, the resolver uses AND-split mode; otherwise `+` selects OR-split mode.
Do not mix them in one condition.

### Math

- `#EXPRESSION#`
- `[#EXPRESSION]`

Working operators are `+`, `-`, `*`, `/`, `%`, unary `-`, and parentheses.
Functions are `cos`, `sin`, `tan`, `acos`, `asin`, `atan`, `atan2`, `abs`,
`floor`, `deg`, `rad`, `rgb`, `sqrt`, `sign`, `max`, `min`, `pow`, `log`,
`round`, `sinh`, `cosh`, `tanh`, `e`, and `pi`.

The tokenizer recognizes additional symbols that the evaluator does not
implement. Do not use `=`, `!`, or `^` as math operators.

### Switch, format, repeated resolution, and literals

- `[:VALUE,CASE:RESULT,...,default:RESULT]` is a switch.
- `[*FORMAT,arg...]` formats typed values. Prefixes include `s:`, `n:`, `d:`,
  and `t:`.
- `[R...]` performs one additional resolution pass.
- `['TEXT]` is a static text block.
- bare `'TEXT'` is literal text until the next quote.

The switch, ternary, and format parsers split delimiters naively. Commas or
colons inside branches and return values are unsafe.

Outside static text, `\X` emits literal `X`. Inside `['...']`, only `\n` and
`\\` have special handling.

Most command parameters resolve automatically. Exceptions include raw
operations and dynamic `createnode`, `createroute`, and `delroute` attributes,
which require the complete `[R...]` form for runtime resolution.

After substitution, ordinary field import is raw. A string containing resolver
syntax remains a string unless the receiving runtime component later calls the
resolver.

## 7. Validation boundaries

- XML well-formedness is necessary but does not validate FT semantics.
- The bundled catalog validates a 5.3.x snapshot only.
- Editor completion is permissive about parent-child structure and dynamic
  attributes.
- Module and XRS reflection fields require their exact manifests or sources.
- Target and plugin checks require the selected run configuration and bundle.
- The final check is a launch with the exact `Framework.currentVersion` and
  target runtime.
