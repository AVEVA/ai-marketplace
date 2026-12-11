# XRS language grammar

This reference describes the XRS language implemented by XR Framework 5.3.0
at source revision `a0026903ec6745e10d0f32c35d4a91a187f747e3`.

XRS resembles C#, but it is a separate interpreter with a smaller,
case-sensitive grammar. Never infer a construct from C# merely because it
looks familiar.

Read [xrs_reference_data.md](xrs_reference_data.md) for provenance, source
precedence, test locations, and known version limits. Read
[xrs_runtime_api.md](xrs_runtime_api.md) for exact runtime and built-in type
methods.

## Contents

1. Safe file and class grammar
2. Lexical rules
3. Types and declarations
4. Statements
5. Expressions and operators
6. Attributes and reflection
7. Inheritance and construction
8. Async and wait
9. Exceptions
10. Unsupported or restricted constructs
11. Authoring checklist

## 1. Safe file and class grammar

The following EBNF is a safe authoring model for the audited implementation.
It deliberately excludes parser accidents and forms that can be parsed but
cannot be instantiated or used reliably.

```ebnf
file              = { namespace-declaration | class-declaration } ;

namespace-declaration
                  = "namespace", identifier, "{",
                    { class-declaration },
                    "}" ;

class-declaration = { attribute },
                    "class", identifier, [ ":", qualified-identifier ],
                    "{", { class-member }, "}" ;

class-member      = { attribute }, constructor-declaration
                  | { field-modifier }, field-declaration
                  | { attribute }, { method-modifier }, method-declaration ;

constructor-declaration
                  = class-name, "(", ")", block ;

field-declaration = type, identifier, [ "=", expression ], ";" ;

method-declaration
                  = return-type, identifier,
                    "(", [ parameter-list ], ")", block ;

field-modifier    = "public" | "private" | "static" ;
method-modifier   = "public"
                  | "private"
                  | "static"
                  | "async"
                  | "virtual"
                  | "override" ;

return-type       = type | "void" ;
parameter-list    = parameter, { ",", parameter } ;
parameter         = type, identifier ;

type              = scalar-type
                  | structured-type
                  | "List", "<", collection-type, ">"
                  | "Dictionary", "<", collection-type, ",",
                    collection-type, ">" ;
scalar-type       = "int" | "double" | "bool" | "string" | "var" ;
structured-type   = "vector2" | "vector3" | "vector4"
                  | "quaternion" | "matrix" | "Json" ;
collection-type   = scalar-type | structured-type ;

attribute         = "[", identifier,
                    [ "(", attribute-argument,
                      { ",", attribute-argument }, ")" ],
                    "]" ;
attribute-argument
                  = identifier, "=", attribute-value ;
attribute-value   = identifier | string-literal | number-literal
                  | "true" | "false" ;

qualified-identifier
                  = identifier, { "::", identifier } ;
class-name        = identifier ;
identifier        = letter, { letter | digit | "_" } ;
number-literal    = [ "-" ], digit, { digit },
                    [ ".", digit, { digit } ] ;
string-literal    = double-quoted-string | single-quoted-string ;
literal           = number-literal | string-literal
                  | "true" | "false" | "null" ;
```

Important constraints:

- A file may contain a top-level class without a namespace.
- A namespace contains classes; there is no `using` import syntax.
- A class has at most one base class.
- A member has one declaration per statement. Do not write `int a, b;`.
- Parameter default values are not supported.
- The parser starts each member as public. Use `private` explicitly when
  privacy is required.
- `protected` is not supported.
- Attributes apply to classes and methods. Use only attributes consumed by the
  selected framework or project.

## 2. Lexical rules

### 2.1 Identifiers

Identifiers use letters, digits, and `_`, and must not start with a digit.
Names are case-sensitive.

Use `::` in qualified names:

```xrs
Feature::Handler
Runtime::Scene
```

The tokenizer merges qualified name segments. `::` is not a general runtime
operator.

### 2.2 Comments

Both comment forms are supported:

```xrs
// Line comment

/*
Block comment
*/
```

### 2.3 Strings

Both single-quoted and double-quoted strings are tokenized:

```xrs
string message = "ready";
Json payload = '{"ready":true}';
```

Use single quotes for JSON when the JSON body contains double quotes.

### 2.4 Numbers

Integer and decimal tokens are supported:

```xrs
int count = 42;
double ratio = 0.5;
double negative = -1.25;
```

Scientific notation such as `1e-3` is not supported by the XRS tokenizer. A
negative sign may be part of a number token or a unary negation.

### 2.5 Literals

Supported primary literals include:

- integer and decimal numbers
- single-quoted and double-quoted strings
- `true`
- `false`
- `null`

Collection and vector braces are declaration-specific initializers, not
general object-construction expressions.

## 3. Types and declarations

### 3.1 Author-facing built-in types

| Category | Types |
|---|---|
| Scalar | `int`, `double`, `bool`, `string` |
| Dynamic reference | `var` |
| Structured value | `vector2`, `vector3`, `vector4`, `quaternion`, `matrix` |
| JSON | `Json` |
| Collection | `List<T>`, `Dictionary<K,V>` |
| Method-only return | `void` |

Use the canonical casing shown above. Class-field, parameter, and return-type
parsing normalizes built-in type names, but method-local declarations dispatch
through case-sensitive runtime names. In particular, write `Json`, `List`, and
`Dictionary` exactly as shown so the same type spelling remains valid in every
declaration context.

The runtime has internal `exception` and field wrapper types. Do not use them
as ordinary author-facing declarations unless a version-matched source or
template explicitly requires them.

### 3.2 Class fields

Class fields use one declaration each:

```xrs
private bool initialized = false;
public string state;
public List<string> items;
```

A class field may omit an initializer. Its runtime value is created from the
declared type.

Because visibility defaults to public, explicitly mark implementation fields
`private`. Public instance fields on a `ScriptObject` can be exposed as XML
fields.

### 3.3 Scalar local variables

Method-local `int`, `double`, `string`, `bool`, and `var` declarations require
an initializer:

```xrs
int count = 0;
double elapsed = 0.0;
string name = "";
bool ready = false;
var node = Runtime::Scene.GetNode("verifiedNode");
```

Do not emit:

```xrs
int count;
```

### 3.4 Vectors, matrices, quaternions, and JSON locals

These types use dedicated declaration handlers and may be default-created:

```xrs
vector2 offset = {0, 0};
vector3 position = {0, 0, 0};
vector4 color = {1, 1, 1, 1};

matrix transform;
transform.Identity();

quaternion rotation;

Json payload = '{"name":"value"}';
```

Use the exact methods in [xrs_runtime_api.md](xrs_runtime_api.md). Do not
invent constructors or static factory methods.

### 3.5 Lists

Safe local forms include:

```xrs
List<string> names;
List<int> values = {1, 2, 3};
```

The parser also supports legacy array-style local syntax in some contexts.
Prefer `List<T>` because it matches the runtime collection abstraction and
active tests.

### 3.6 Dictionaries

Safe local forms include:

```xrs
Dictionary<string,string> values;
Dictionary<string,int> counts = {{"first",1},{"second",2}};
```

Mutation uses `Set`, not `Add`:

```xrs
values.Set("key", "value");
```

### 3.7 Collection limitations

Collection element, key, and value types are resolved through the runtime
`FTValue` type model. Support is not equivalent to arbitrary C# generics.

- Do not declare custom generic types.
- Do not nest generic collections unless an exact framework test demonstrates
  that combination.
- Do not assume a method-local `List<Json>` or
  `Dictionary<string,Json>` is valid. Method-local collection creation uses a
  case-sensitive type lookup that does not reliably accept `Json`.
- Prefer combinations demonstrated in the version-matched
  `modules\xrsScript_test` corpus.

## 4. Statements

```ebnf
block             = "{", { statement }, "}" ;

statement         = block
                  | local-declaration
                  | expression-statement, ";"
                  | if-statement
                  | while-statement
                  | for-statement
                  | foreach-statement
                  | wait-statement
                  | return-statement
                  | break-statement
                  | continue-statement
                  | try-statement
                  | throw-statement ;

local-declaration = scalar-type, identifier, "=", expression, ";"
                  | structured-type, identifier,
                    [ "=", structured-declaration-value ], ";"
                  | list-type, identifier,
                    [ "=", ( expression | list-initializer ) ], ";"
                  | dictionary-type, identifier,
                    [ "=", ( expression | dictionary-initializer ) ], ";" ;

list-type         = "List", "<", collection-type, ">" ;
dictionary-type   = "Dictionary", "<", collection-type, ",",
                    collection-type, ">" ;

structured-declaration-value
                  = expression | vector-initializer | matrix-initializer ;
list-initializer  = "{", [ expression, { ",", expression } ], "}" ;
dictionary-initializer
                  = "{", [ dictionary-entry, { ",", dictionary-entry } ], "}" ;
dictionary-entry  = "{", expression, ",", expression, "}" ;
vector-initializer
                  = "{", expression, ",", expression,
                    [ ",", expression, [ ",", expression ] ], "}" ;
matrix-initializer
                  = "{", expression, { ",", expression }, "}" ;

if-statement      = "if", "(", expression, ")", body,
                    { "else", "if", "(", expression, ")", body },
                    [ "else", body ] ;

while-statement   = "while", "(", expression, ")", body ;

for-statement     = "for", "(",
                    statement-expression, ";",
                    expression, ";",
                    statement-expression,
                    ")", body ;

statement-expression
                  = expression-statement
                  | scalar-type, identifier, "=", expression ;

foreach-statement = "foreach", "(",
                    ( type, identifier | identifier ),
                    "in", expression, ")", body ;

wait-statement    = "wait", "(", expression, ")", ";" ;
return-statement  = "return", [ expression ], ";" ;
break-statement   = "break", ";" ;
continue-statement
                  = "continue", ";" ;

body              = block | statement ;
```

`for` initialization and update each contain one statement expression. Do not
emit comma-separated expression lists.

A `matrix-initializer` must contain exactly sixteen numeric expressions.
`vector2`, `vector3`, and `vector4` initializers must contain exactly two,
three, and four numeric expressions respectively. A quaternion uses the
four-component initializer form.

`foreach` iterates an XRS `List<T>`. The loop variable type must match the list
element type.

`do ... while` is not implemented.

Variables introduced by a `local-declaration` have method-wide scope, even
when declared inside a block. A declaration inside a loop fails if execution
reaches it again because the variable already exists. Declare the variable
before the loop and assign to it inside the loop instead.

The declaration in `LocalDeclarationLoopError` fails on the second iteration;
`LocalDeclarationLoopCorrect` avoids redeclaring the variable:

```xrs
private void LocalDeclarationLoopError()
{
    for (int i = 0; i < 2; i++)
    {
        string value = "";
    }
}

private void LocalDeclarationLoopCorrect()
{
    string value = "";
    for (int i = 0; i < 2; i++)
    {
        value = "";
    }
}
```

Once a declaration inside a block has executed, the variable remains
accessible outside that block. Do not rely on it if the block may not execute:

```xrs
private void LocalDeclarationScope()
{
    if (true)
    {
        string message = "my text";
    }

    Runtime::Environment.Print(message);
}
```

## 5. Expressions and operators

### 5.1 Primary and postfix forms

```ebnf
expression-statement
                  = assignment-expression | postfix-mutation | expression ;
assignment-expression
                  = assignable, assignment-operator, expression ;
postfix-mutation  = assignable, ( "++" | "--" ) ;
assignment-operator
                  = "=" | "+=" | "-=" | "*=" | "/=" | "%=" ;

expression        = unary-expression,
                    { binary-operator, unary-expression } ;
unary-expression  = [ "!" | "-" ], postfix-expression ;
postfix-expression
                  = primary,
                    { ".", identifier, [ call-arguments ]
                    | "[", expression, "]"
                    | call-arguments } ;
primary           = identifier | qualified-identifier | literal
                  | "(", expression, ")" ;
call-arguments    = "(", [ expression, { ",", expression } ], ")" ;
assignable        = identifier,
                    { ".", identifier | "[", expression, "]" } ;
binary-operator   = "+" | "-" | "*" | "/" | "%" | "^"
                  | ">" | ">=" | "<" | "<=" | "==" | "!="
                  | "&&" | "||" ;
```

Safe expression forms include:

- literals
- local, parameter, field, and static-field references
- `this`
- qualified class references
- method calls
- member access with `.`
- collection index access with `[]`
- parenthesized expressions

Examples:

```xrs
state = "ready";
Runtime::Environment.Print(this.state);
string first = names[0];
OtherNamespace::Utilities.Process();
```

There is no general `new Type(...)` object construction expression.

`this.member` is supported for reading or passing the current object/member.
The audited assignment path does not accept `this.member` as a target; assign
an instance field through its unqualified name.

### 5.2 Assignment and mutation

Supported assignment forms include:

```xrs
value = expression;
value += expression;
value -= expression;
value *= expression;
value /= expression;
value %= expression;
value++;
value--;
```

Increment and decrement are postfix only. Do not emit `++value` or `--value`.

### 5.3 Unary operators

Supported unary operations are:

- `-` for numeric negation
- `!` for boolean negation

Do not assume unary `+` support.

### 5.4 Binary operators and precedence

The audited runtime merges operators using these precedence groups:

| Priority | Operators |
|---|---|
| 3 | `*`, `/`, `%` |
| 2 | `+`, `-` |
| 1 | `>`, `>=`, `<`, `<=`, `==`, `!=` |
| 0 | `&&`, `||`, `^`, and other valid type-specific operations |

This is not C# precedence. In particular, `&&` and `||` share the same lowest
priority. Parenthesize mixed logical expressions to make the intended grouping
explicit.

Operator support is type-specific:

- numbers support arithmetic and comparisons;
- booleans support `&&`, `||`, `==`, and `!=`;
- strings and collections expose their own supported operations;
- `vector * vector` is a dot product;
- `vector3 ^ vector3` is a cross product;
- `vector * scalar` and `vector / scalar` are scalar operations.

Consult [xrs_runtime_api.md](xrs_runtime_api.md) before applying an operator to
a structured type.

## 6. Attributes and reflection

XRS attributes are runtime metadata, not C#/.NET attributes. This
non-test example marks code-coverage metadata:

```xrs
[coverage(area="module")]
class Handler
{
    [coverage(skip=true)]
    public void GeneratedBridge()
    {
    }
}
```

Rules:

- Attributes may precede classes and methods.
- Attribute parameters use `name=value`.
- Use strings or values accepted by the consuming reflection workflow.
- An attribute is meaningful only when the selected project contains code that
  discovers and interprets it.
- The active 5.3.0 unit-test module uses `UnitTest`, `TestSetup`, and
  `TestCleanup`.

Use [xrs_info.md](xrs_info.md) for the complete active test pattern.

## 7. Inheritance and construction

### 7.1 Single inheritance

```xrs
class BaseHandler
{
    public virtual void Process()
    {
    }
}

class SpecializedHandler : BaseHandler
{
    public override void Process()
    {
    }
}
```

Rules:

- Only one base class is supported.
- The base class must already be available to the runtime.
- An inherited method can be replaced only when the base method is `virtual`
  and the derived method is `override`.
- Interfaces, abstract classes, and multiple inheritance are not supported.
- `protected` is not supported; choose `public` or `private`.

### 7.2 Constructors

A constructor uses the class name and has no return type:

```xrs
class Handler
{
    Handler()
    {
    }
}
```

The parser can read constructor parameter declarations, but there is no general
XRS object-construction expression. `ScriptObject` initialization
automatically invokes only the zero-argument constructor. Therefore:

- use a parameterless constructor for XML-instantiated classes;
- pass configuration through public ScriptObject fields or explicit methods;
- do not emit `new Handler(...)`.

When an inherited class must invoke base initialization, use the
version-matched pattern demonstrated by the framework source. Do not infer C#
constructor syntax.

## 8. Async and wait

Mark a method `async` when it contains `wait`:

```xrs
private async void WaitForNode()
{
    wait(!Runtime::Scene.ExistsNode("verifiedNode"));
    var node = Runtime::Scene.GetNode("verifiedNode");
}
```

`wait(condition)` semantics are:

- while the condition evaluates to `true`, execution remains suspended;
- execution resumes when it evaluates to `false`;
- `wait` is legal only inside an `async` method.

Start asynchronous execution with:

```xrs
Runtime::Environment.StartAsync(WaitForNode());
```

Calling an async method does not by itself establish the supported scheduling
contract. Use `StartAsync` unless an exact runtime API explicitly consumes the
async method reference.

Avoid tight recursive async loops. When repetition is required, include a
condition that remains true for at least one update or use a
version-matched frame/time helper.

XML `execute script="..."` rejects async XRS methods in the audited runtime.
Use a synchronous public entry method that calls `StartAsync` when XML must
trigger asynchronous work.

Despite its name, XRS `async` is not truly asynchronous. Execution timing is fully deterministic and follows this flow:

1. `StartAsync` adds the method to the async queue, which is processed every game frame. As a result, calling `StartAsync` delays the method's first execution by one frame. A common pattern is to use `StartAsync` to defer a method by one frame, even when the method contains no `wait` statements.
2. Each time the async queue is processed, the method is dequeued and runs until it reaches a `wait` statement, which is then evaluated:
   - If `wait` returns `true`, the method is re-enqueued with a pointer to the line of that `wait` statement. On the next game frame, execution resumes from that line, so the `wait` is evaluated again.
   - If `wait` returns `false`, execution continues with the next statement.
3. When the method completes (reaches its end or a `return` statement), it is not re-enqueued.

**Keep `wait` statements at the root level of the method**

Because execution resumes directly from the `wait` line, the context of any enclosing block is lost. As a best practice, place `wait` statements only at the root level of the method body, never inside a block (`if`/`else`, loops, `try`, and so on), to avoid unexpected behaviour.

For example, the following code throws a runtime error when execution resumes from the `wait` line and reaches the `else` keyword:

```xrs
private static bool shouldWait(int framesWaiting, int toWait)
{
	return framesWaiting < toWait;
}

public static async void WaitInsideBlockBadPractice()
{
	bool aBool = true;
	int waitCount = 0;
	if (aBool)
	{
		wait(shouldWait(waitCount++,2));			
	}
	else // Throws an exception: after resuming from wait, as the if-block context is lost. [FATAL] [XRS0066] Exception while static loop - Function/variable/object: else not found in class Navigation::Handler
	{
		Runtime::Environment.Print("I will never be executed");
	}
}
```

**Execution order within a frame**

Within each game frame, the async queue is processed after `runSensor` and before `updateInEngine` and route resolutions. Take this order into account when designing behaviours that require tight synchronization.

## 9. Exceptions

The audited runtime supports structured exception handling:

```ebnf
try-statement     = "try", block,
                    ( "catch", "(", "Exception", identifier, ")", block,
                      [ "finally", block ]
                    | "finally", block ) ;

throw-statement   = "throw", exception-expression, ";" ;
exception-expression
                  = "new", "Exception", "(",
                    expression, ",", expression, ")"
                  | identifier ;
```

Example:

```xrs
try
{
    throw new Exception("ValidationError", "Invalid value");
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

The runtime also supports rethrowing an exception variable:

```xrs
throw e;
```

Constraints:

- `catch` must use `Exception` followed by a local variable name.
- `try`, `catch`, and `finally` require braces.
- A `return` inside `finally` is rejected.
- `new` in `throw new Exception(...)` is a special exception syntax, not
  general object construction.

## 10. Unsupported or restricted constructs

| Construct | Status in audited 5.3.0 XRS |
|---|---|
| `using` imports | Unsupported |
| interfaces | Unsupported |
| abstract classes/methods | Unsupported |
| multiple inheritance | Unsupported |
| `protected` | Unsupported |
| `do ... while` | Unsupported |
| lambda expressions | Unsupported |
| C# properties | Unsupported; use fields and methods |
| general `new Type(...)` | Unsupported |
| custom generic types | Unsupported |
| generic methods | Unsupported |
| default parameter values | Unsupported |
| multiple declarators | Unsupported |
| scientific notation literals | Unsupported |
| prefix `++` / `--` | Unsupported |
| arbitrary nested generics | Not a safe authoring assumption |
| method-local JSON collections | Not reliably supported |

## 11. Authoring checklist

Before emitting XRS:

1. Determine the project's exact `Framework.currentVersion`.
2. Use this grammar only for the XR Framework 5.3.x line unless the target
   source has been compared.
3. Preserve identifier, type, method, and namespace casing.
4. Use only the declared built-in types and demonstrated collection
   combinations.
5. Declare one field or local per statement.
6. Initialize scalar locals.
7. Use no default parameter values or generic method parameters.
8. Parenthesize mixed logical expressions.
9. Keep `wait` inside `async` methods and remember that it waits while true.
10. Use attributes for reflection-driven workflows such as active unit tests.
11. Use a parameterless constructor for `ScriptObject` classes.
12. Validate every runtime and built-in method against
    [xrs_runtime_api.md](xrs_runtime_api.md).
13. Validate XML-visible fields and methods against the exact included class.
14. Treat successful tokenization as preliminary; validate with the exact
    project/runtime.
