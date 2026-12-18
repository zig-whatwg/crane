## 1. Introduction

*This section is not normative.*

 At this time, this specification only defines [custom
functions](#custom-function),
which operate at the level of CSS values. It is expected that it will
define \"mixins\" later, which are functions that operate at the style
rule level.

[Custom
properties](https://drafts.csswg.org/css-variables-2/#custom-property) give authors a lot of power to define useful, sometimes
complex values in one place, and then re-use them across their
stylesheet. They can vary across the document, or based on Media Queries
or other conditionals, making them very flexible and responsive.

However, their values are *fixed* at the point they're defined, unable
to be changed except by fully overriding their previous definition: a
[\--shadow: 2px 2px var(\--shadow-color)]
declaration takes its [\--shadow-color] value from the element
it's declared on, and later changes to [\--shadow-color] on
descendant elements don't alter the value of [\--shadow] for them;
they continue to use the shadow color defined where [\--shadow]
was defined. This is a common source of confusion for authors making
heavy use of composite variables like this.

[Custom functions](#custom-function) allow authors the same power as [custom
properties](https://drafts.csswg.org/css-variables-2/#custom-property), but *parameterized*: they have the same flexibility
and conditionality as a [custom property]
definition, but take values from other custom properties (or explicitly
as arguments) *at the point of use*. For example, instead of a
[\--shadow] [custom property], a
[\--shadow()] [custom function] could
be defined instead, like:

```
@function --shadow(--shadow-color <color> : inherit) {
 /* If --shadow-color argument isn't passed,
 or doesn't successfully parse as a <color>,
 try to use the --shadow-color *property*
 from the element instead */

 /* var(--shadow-color) refers to the --shadow-color parameter,
 rather than a custom property,
 but can still use a fallback value as normal */
 result: 2px 2px var(--shadow-color, black);
}

.foo {
 --shadow-color: blue;
 box-shadow: --shadow(); /* produces a blue shadow */
 /* or just */
 box-shadow: --shadow(blue);
}
```

Tests

- [function-in-media.html](https://wpt.fyi/results/css/css-mixins/functions/function-in-media.html "css/css-mixins/functions/function-in-media.html")
 [[(live
 test)]](http://wpt.live/css/css-mixins/functions/function-in-media.html)
 [[(source)]](https://github.com/web-platform-tests/wpt/blob/master/css/css-mixins/functions/function-in-media.html)
- [local-inherit-substitution.html](https://wpt.fyi/results/css/css-mixins/functions/local-inherit-substitution.html "css/css-mixins/functions/local-inherit-substitution.html")
 [[(live
 test)]](http://wpt.live/css/css-mixins/functions/local-inherit-substitution.html)
 [[(source)]](https://github.com/web-platform-tests/wpt/blob/master/css/css-mixins/functions/local-inherit-substitution.html)
- [local-var-substitution.html](https://wpt.fyi/results/css/css-mixins/functions/local-var-substitution.html "css/css-mixins/functions/local-var-substitution.html")
 [[(live
 test)]](http://wpt.live/css/css-mixins/functions/local-var-substitution.html)
 [[(source)]](https://github.com/web-platform-tests/wpt/blob/master/css/css-mixins/functions/local-var-substitution.html)

## 2. Defining Custom Functions

A [custom function](#custom-function) can be thought of as an advanced [custom
property](https://drafts.csswg.org/css-variables-2/#custom-property), which instead of being substituted by a single fixed
value, computes its substitution value based on [function
parameters](#custom-function-function-parameter) and the value of [custom
properties] at the point it's invoked. Rather
than the
[var()](https://drafts.csswg.org/css-variables-2/#funcdef-var) syntax that [custom
properties] use for substitution, [custom
functions] are invoked by
[\<dashed-function\>](#typedef-dashed-function) syntax, allowing additional values to
be passed as arguments.

A simple [custom
function](#custom-function)
to negate a value can be defined as follows:

```
@function --negative(--value) {
 result: calc(-1 * var(--value));
}
```

Then, that function can be referenced with [\--negative()] in some
declaration:

```
html {
 --gap: 1em;
 padding: --negative(var(--gap));
 /* or by passing the value explicitly, like: */
 padding: --negative(1em);
}
```

[\<dashed-function\>](#typedef-dashed-function)s are [arbitrary substitution
functions](https://drafts.csswg.org/css-values-5/#arbitrary-substitution-function), like
[var()](https://drafts.csswg.org/css-variables-2/#funcdef-var). Their presence in a property's value causes it
to be assumed valid at parse time, and only evaluated and parsed at
computed-value time, after [arbitrary
substitution](https://drafts.csswg.org/css-values-5/#substitute-arbitrary-substitution-function) has occurred.

### [2.1. ][The [\@function] Rule]
The [\@function](#at-ruledef-function) rule defines a [custom function], and consists of a name, a
list of
[parameters](#custom-function-function-parameter), a [function body], and
optionally a [return type]
described by a [syntax
definition](https://drafts.css-houdini.org/css-properties-values-api-1/#syntax-definition).

Each [function parameter]
consists of a name
([\<custom-property-name\>](https://drafts.csswg.org/css-variables-2/#typedef-custom-property-name)); optionally a [parameter
type], described
by a [syntax
definition](https://drafts.css-houdini.org/css-properties-values-api-1/#syntax-definition); and optionally a [default
value].

```
<@function> = @function <function-token> <function-parameter>#? ,? )
 [ returns <css-type> ]?
{
 <declaration-rule-list>
}

<function-parameter> = <custom-property-name> <css-type>? [ : <default-value> ]?
<css-type> = <syntax-component> | <type()>
<default-value> = <declaration-value>?
<type()> = type( <syntax> )
```

Tests

- [at-function-parsing.html](https://wpt.fyi/results/css/css-mixins/functions/at-function-parsing.html "css/css-mixins/functions/at-function-parsing.html")
 [[(live
 test)]](http://wpt.live/css/css-mixins/functions/at-function-parsing.html)
 [[(source)]](https://github.com/web-platform-tests/wpt/blob/master/css/css-mixins/functions/at-function-parsing.html)
- [dashed-function-named-arg.tentative.html](https://wpt.fyi/results/css/css-mixins/functions/dashed-function-named-arg.tentative.html "css/css-mixins/functions/dashed-function-named-arg.tentative.html")
 [[(live
 test)]](http://wpt.live/css/css-mixins/functions/dashed-function-named-arg.tentative.html)
 [[(source)]](https://github.com/web-platform-tests/wpt/blob/master/css/css-mixins/functions/dashed-function-named-arg.tentative.html)
- [dashed-function-parsing.html](https://wpt.fyi/results/css/css-mixins/functions/dashed-function-parsing.html "css/css-mixins/functions/dashed-function-parsing.html")
 [[(live
 test)]](http://wpt.live/css/css-mixins/functions/dashed-function-parsing.html)
 [[(source)]](https://github.com/web-platform-tests/wpt/blob/master/css/css-mixins/functions/dashed-function-parsing.html)

If a [default
value](#custom-function-parameter-default-value) and a [parameter
type](#custom-function-parameter-parameter-type) are both provided, then the [default
value] must
[parse](https://drafts.csswg.org/css-syntax-3/#css-parse-something-according-to-a-css-grammar) successfully according to that [parameter
type]'s syntax.
Otherwise, the
[\@function](#at-ruledef-function) rule is invalid.

Whether a [default
value](#custom-function-parameter-default-value) is provided or omitted is determined by the presence or
absence of the colon; an empty [default
value] (like
\`@function \--x(\--arg:)\`) is perfectly valid.

 A final trailing comma is allowed after the arguments,
to make formatting arguments across multiple lines easier.

#### 2.1.1. The Function Prelude

The
[\<function-token\>](https://drafts.csswg.org/css-syntax-3/#typedef-function-token) production must start with two dashes
(U+002D HYPHEN-MINUS), similar to
[\<dashed-ident\>](https://drafts.csswg.org/css-values-4/#typedef-dashed-ident), or else the definition is invalid.

The name of the resulting [custom
function](#custom-function)
is given by the name of the
[\<function-token\>](https://drafts.csswg.org/css-syntax-3/#typedef-function-token). The optional [function
parameters](#custom-function-function-parameter) are given by the
[\<function-parameter\>](#typedef-function-parameter) values (defaulting to an empty set),
and the optional [return
type](#custom-function-return-type) is given by the
[\<css-type\>](#typedef-css-type) following the [returns] keyword
(defaulting to [type(\*)]).

If the
[\<css-type\>](#typedef-css-type) of a [function
parameter](#custom-function-function-parameter) or [return
type](#custom-function-return-type) can be described by a single
[\<syntax-component\>](https://drafts.csswg.org/css-values-5/#typedef-syntax-component), then the
[type()](#funcdef-function-type) function can be omitted:

```
@function --foo(--a <length>) { /* ... */ }
@function --foo(--a <color>) { /* ... */ }
@function --foo(--a <length>+) { /* ... */ }
```

However, any
[\<syntax\>](https://drafts.csswg.org/css-values-5/#typedef-syntax) that requires a
[\<syntax-combinator\>](https://drafts.csswg.org/css-values-5/#typedef-syntax-combinator) needs to be wrapped in the
[type()](#funcdef-function-type) function:

```
@function --foo(--a type(<number> | <percentage>)) { /* ... */ }
```

The name of a
[\@function](#at-ruledef-function) rule is a [tree-scoped
name](https://drafts.csswg.org/css-shadow-1/#css-tree-scoped-name). If more than one
[\@function] exists for a given
name, then the rule in the stronger cascade layer wins, and rules
defined later win within the same layer.

If the [function
parameters](#custom-function-function-parameter) contain the same
[\<custom-property-name\>](https://drafts.csswg.org/css-variables-2/#typedef-custom-property-name) more than once, then the
[\@function](#at-ruledef-function) rule is invalid.

#### 2.1.2. The Function Body

The body of a
[\@function](#at-ruledef-function) rule accepts [conditional group
rules](https://drafts.csswg.org/css-conditional-3/#conditional-group-rule), such as
[\@media](https://drafts.csswg.org/css-conditional-3/#at-ruledef-media). Additionally, it accepts the following
descriptors:

- The
 [result](#descdef-function-result) descriptor, which determines the
 result of [evaluating the
 function](#evaluate-a-custom-function). If no [result] descriptor exists, the function is valid, but always
 returns the [guaranteed-invalid
 value](https://drafts.csswg.org/css-variables-2/#guaranteed-invalid-value).

- [Custom
 properties](https://drafts.csswg.org/css-variables-2/#custom-property), providing [local variables].

Unknown descriptors are invalid and ignored, but do not make the
[\@function](#at-ruledef-function) rule itself invalid.

### 2.2. The [result Descriptor]
Name:

[result]

For:

[\@function](#at-ruledef-function)

Value:

[\<declaration-value\>](https://drafts.csswg.org/css-syntax-3/#typedef-declaration-value)[?](https://drafts.csswg.org/css-values-4/#mult-opt)

Initial:

n/a (see prose)

The [result](#descdef-function-result) descriptor defines the result of
[evaluating](#evaluate-a-custom-function) the [custom
function](#custom-function)
defined by its
[\@function](#at-ruledef-function) rule. Using
[var()](https://drafts.csswg.org/css-variables-2/#funcdef-var) functions, it can reference [function
parameters](#custom-function-function-parameter), [local
variables](#local-variables),
as well as other [custom functions] via
[\<dashed-function\>](#typedef-dashed-function)s.

If the
[function](https://drafts.csswg.org/css-syntax-3/#function) has a [return
type](#custom-function-return-type),
[result](#descdef-function-result) actually uses that as its grammar (as if
it were a [registered custom
property](https://drafts.css-houdini.org/css-properties-values-api-1/#registered-custom-property) with that as its syntax), rather than the generic value
in the table above.

### 2.3. Arguments & Local Variables

*This section is non-normative.*

Within a [custom function's](#custom-function) [function
body](#custom-function-function-body), the
[var()](https://drafts.csswg.org/css-variables-2/#funcdef-var) function can access [local
variables](#local-variables)
(the [custom
properties](https://drafts.csswg.org/css-variables-2/#custom-property) defined in the [function
body]), [function
parameters](#custom-function-function-parameter) (the values passed to the function, or set to default
values), and [custom properties] defined at
the *call site* (an element, or another [custom
function]).

In that list, earlier things \"win\" over later things of the same
name---​if you have a [local
variable](#local-variables)
named [\--foo], [var(\--foo)] will be substituted by that
[local variable], not by an argument or a
custom property defined outside. The other values can still be
*accessed*, however: setting the [\--foo] local variable to
[initial](https://drafts.csswg.org/css-cascade-5/#valdef-all-initial) will resolve it to the [\--foo] parameter,
while
[inherit](https://drafts.csswg.org/css-cascade-5/#valdef-all-inherit) will resolve it to the [\--foo] custom
property from the call site.

A [custom
function](#custom-function)
can access [local variables](#local-variables) and [function
parameters](#custom-function-function-parameter) from functions higher up in the call stack:

```
@function --outer(--outer-arg) {
 --outer-local: 2;
 result: --inner();
}
@function --inner() returns <number> {
 result: calc(var(--outer-arg) + var(--outer-local));
}
div {
 z-index: --outer(1); /* 3 */
}
```

Similarly, [custom
properties](https://drafts.csswg.org/css-variables-2/#custom-property) are implicitly available:

```
@function --double-z() returns <number> {
 result: calc(var(--z) * 2);
}
div {
 --z: 3;
 z-index: --double-z(); /* 6 */
}
```

But [function
parameters](#custom-function-function-parameter) \"shadow\" [custom
properties](https://drafts.csswg.org/css-variables-2/#custom-property), and [local
variables](#local-variables)
\"shadow\" both:

```
@function --add-a-b-c(--b, --c) {
 --c: 300;
 result: calc(var(--a) + var(--b) + var(--c));
 /* uses the --a from the call site's custom property,
 the --b from the function parameter,
 and the --c from the local variable */
}
div {
 --a: 1;
 --b: 2;
 --c: 3;
 z-index: --add-a-b-c(20, 30); /* 321 */
}
```

#### [2.3.1. ][ Argument/Local Cascading: the [initial](https://drafts.csswg.org/css-cascade-5/#valdef-all-initial) and [inherit](https://drafts.csswg.org/css-cascade-5/#valdef-all-inherit) keywords]
*This section is non-normative. The normative definition of these
concepts is in [§ 3.1 Evaluating Custom
Functions](#evaluating-custom-functions).*

When evaluating a [custom
function](#custom-function),
first the [function
parameters](#custom-function-function-parameter) are evaluated together, as if they were custom
properties (registered with the appropriate syntax and initial values)
on a hypothetical child element. This means they'll see the inherited
values of normal [custom
properties](https://drafts.csswg.org/css-variables-2/#custom-property), and can reference each other in any (non-cyclic)
order; there's no defined evaluation order of the arguments.

While evaluating the parameters, the
[initial](https://drafts.csswg.org/css-cascade-5/#valdef-all-initial) keyword resolves to the [guaranteed-invalid
value](https://drafts.csswg.org/css-variables-2/#guaranteed-invalid-value), while
[inherit](https://drafts.csswg.org/css-cascade-5/#valdef-all-inherit) resolves to the inherited value of the
same-named [custom
property](https://drafts.csswg.org/css-variables-2/#custom-property) in the calling context (usually the element being
styled).

After parameters are resolved, the [custom
function](#custom-function)
resolves its body styles in the same way, with all the parameters added
as [local variables](#local-variables) at the top of the [function
body](#custom-function-function-body) and set to their resolved value. In this phase, the
[initial](https://drafts.csswg.org/css-cascade-5/#valdef-all-initial) keyword resolves to that resolved value, but
[inherit](https://drafts.csswg.org/css-cascade-5/#valdef-all-inherit) still resolves to the inherited value of the
same-named [custom
property](https://drafts.csswg.org/css-variables-2/#custom-property) in the calling context.

```
@function --args(--one, --two: initial, --three:inherit) {
 result: none;
}
```

While evaluating the arguments, \--one and \--two are identical in this
example; \--one has no default value, which is identical to specifically
having the [guaranteed-invalid
value](https://drafts.csswg.org/css-variables-2/#guaranteed-invalid-value) as an initial value like \--two does.

Meanwhile, \--three's default value is the value of [\--three] on
the calling element.

```
@function --refs(
 --one: calc(var(--two) + var(--three)),
 --two: 5,
 --three: calc(var(--two) + 1),
) returns <integer> {
 result: var(--one);
}
```

In this example, both \--one and \--three refer to \--two, pointing both
forward and backward in the argument list, because order doesn't matter,
just like properties on an element.

Chained references are also just fine, so long as they're not cyclic. In
this example, [\--refs()] called with no arguments will return 11.

```
@function --body(
 --one: 10px,
 --two: 20px,
 --three: 30px,
) returns <length> {
 --one: initial;
 --two: initial;
 --three: inherit;
 --four: inherit;
 result: calc(var(--one) + var(--two) + var(--three) + var(--four));
}

.foo {
 --one: 1px;
 --two: 2px;
 --three: 3px;
 --four: 4px;
 width: --body(5px);
}
```

This example shows off a few more things in combination.

First, the resolved values of the parameters are 5px (from the passed
argument for \--one), 20px, and 30px (from the default values for \--two
and \--three).

Then, in the body, \--one becomes 5px and \--two becomes 20px (the
values resolved in the parameter phase), while \--three and \--four
become 3px and 4px (the values of the [custom
properties](https://drafts.csswg.org/css-variables-2/#custom-property) on the calling element). The final result is 32px.

## 3. Using Custom Functions

Similar to how the value of a [custom
property](https://drafts.csswg.org/css-variables-2/#custom-property) can be substituted into the value of another property
with
[var()](https://drafts.csswg.org/css-variables-2/#funcdef-var), the result of a [custom
function](#custom-function)
evaluation can be substituted into the value of a property with a
[\<dashed-function\>](#typedef-dashed-function).

A
[[\<dashed-function\>](#typedef-dashed-function)] is a [functional
notation](https://drafts.csswg.org/css-values-4/#functional-notation) whose function name starts with two dashes (U+002D
HYPHEN-MINUS). Its [argument
grammar](https://drafts.csswg.org/css-values-5/#argument-grammar) is:

```
<dashed-function> = --*( [ <declaration-value>? ]#? ,? )
```

 That is, a comma-separated list of anything (including
an empty value), optionally with a final trailing comma.

The comma-separated values provide the arguments to the function,
matched up with the corresponding [function
parameters](#custom-function-function-parameter). Each
[\<declaration-value\>](https://drafts.csswg.org/css-syntax-3/#typedef-declaration-value) has leading/trailing whitespace
trimmed from it. If the final argument is empty, it's dropped.

 This is similar to the JS function call (and array
literal) syntax where a final trailing comma *does not* pass an argument
(or array value), so you can format the function/literal across multiple
lines and end every line with a comma. If you do want to pass an empty
final argument, put *another* comma after it, like [\--func(1,
2,,)] (or [\--solo(,)] to pass a single empty argument).

A
[\<dashed-function\>](#typedef-dashed-function) can only be used where
[var()](https://drafts.csswg.org/css-variables-2/#funcdef-var) is allowed.

If a property contains one or more
[\<dashed-function\>](#typedef-dashed-function)s, the entire property's grammar must
be assumed to be valid at parse time. At computed-value time, every
[\<dashed-function\>]
must be
[replaced](#replace-a-dashed-function) before finally being checked against the property's
grammar.

 Within the body of a [custom
function](#custom-function),
[var()](https://drafts.csswg.org/css-variables-2/#funcdef-var) functions might resolve differently than on the
element the
[\<dashed-function\>](#typedef-dashed-function) is used on. See [§ 3.1 Evaluating
Custom Functions](#evaluating-custom-functions).

A
[\<dashed-function\>](#typedef-dashed-function) is evaluated in some context: either
in a property value on an element (or in a descriptor that is eventually
treated like a property on an element, such as in
[\@keyframes](https://drafts.csswg.org/css-animations-1/#at-ruledef-keyframes)), or in a descriptor in the [function
body](#custom-function-function-body) of another [custom
function](#custom-function)
that is being applied to a \"hypothetical\" element. Either way, this
provides a [calling context], which contains the property or descriptor
name containing the
[\<dashed-function\>],
and the element (or \"hypothetical\" element) that property/descriptor
is being applied to.

As [calling contexts](#calling-context) are nested by
[\<dashed-function\>](#typedef-dashed-function) evaluations *inside of* [custom
functions](#custom-function), a [calling context's] [root
element] is the real
element at the root of the [calling context]
stack.

To [replace a dashed function] `dashed function`,
with a list of `arguments`:

1. Let `function` be the result of dereferencing the
 `dashed function`'s name as a [tree-scoped
 reference](https://drafts.csswg.org/css-shadow-1/#css-tree-scoped-reference). If no such name exists, return the
 [guaranteed-invalid
 value](https://drafts.csswg.org/css-variables-2/#guaranteed-invalid-value).

2. For each `arg` in `arguments`, [substitute
 arbitrary substitution
 functions](https://drafts.csswg.org/css-values-5/#substitute-arbitrary-substitution-function) in `arg`, and replace `arg`
 with the result.

 This may leave some (or all) arguments as the
 [guaranteed-invalid
 value](https://drafts.csswg.org/css-variables-2/#guaranteed-invalid-value), triggering [default
 values](#custom-function-parameter-default-value) (if any).

3. If `dashed function` is being substituted into a property
 on an element, let `calling context` be a [calling
 context](#calling-context) with that element and that property

 Otherwise, it's being substituted into a descriptor on a
 \"hypothetical element\", while evaluating another [custom
 function](#custom-function). Let `calling context` be a [calling
 context](#calling-context) with that \"hypothetical element\" and that
 descriptor.

4. [Evaluate a custom
 function](#evaluate-a-custom-function), using `function`,
 `arguments`, and `calling context`, and return
 the [equivalent token
 sequence](https://drafts.css-houdini.org/css-properties-values-api-1/#equivalent-token-sequence) of the value resulting from the evaluation.

- [dashed-function-eval.html](https://wpt.fyi/results/css/css-mixins/functions/dashed-function-eval.html "css/css-mixins/functions/dashed-function-eval.html")
 [[(live
 test)]](http://wpt.live/css/css-mixins/functions/dashed-function-eval.html)
 [[(source)]](https://github.com/web-platform-tests/wpt/blob/master/css/css-mixins/functions/dashed-function-eval.html)
- [dashed-function-standard-property.html](https://wpt.fyi/results/css/css-mixins/functions/dashed-function-standard-property.html "css/css-mixins/functions/dashed-function-standard-property.html")
 [[(live
 test)]](http://wpt.live/css/css-mixins/functions/dashed-function-standard-property.html)
 [[(source)]](https://github.com/web-platform-tests/wpt/blob/master/css/css-mixins/functions/dashed-function-standard-property.html)
- [function-attr.html](https://wpt.fyi/results/css/css-mixins/functions/function-attr.html "css/css-mixins/functions/function-attr.html")
 [[(live
 test)]](http://wpt.live/css/css-mixins/functions/function-attr.html)
 [[(source)]](https://github.com/web-platform-tests/wpt/blob/master/css/css-mixins/functions/function-attr.html)
- [function-shadow-animations.html](https://wpt.fyi/results/css/css-mixins/functions/function-shadow-animations.html "css/css-mixins/functions/function-shadow-animations.html")
 [[(live
 test)]](http://wpt.live/css/css-mixins/functions/function-shadow-animations.html)
 [[(source)]](https://github.com/web-platform-tests/wpt/blob/master/css/css-mixins/functions/function-shadow-animations.html)
- [function-shadow-cache.html](https://wpt.fyi/results/css/css-mixins/functions/function-shadow-cache.html "css/css-mixins/functions/function-shadow-cache.html")
 [[(live
 test)]](http://wpt.live/css/css-mixins/functions/function-shadow-cache.html)
 [[(source)]](https://github.com/web-platform-tests/wpt/blob/master/css/css-mixins/functions/function-shadow-cache.html)
- [function-shadow-container.html](https://wpt.fyi/results/css/css-mixins/functions/function-shadow-container.html "css/css-mixins/functions/function-shadow-container.html")
 [[(live
 test)]](http://wpt.live/css/css-mixins/functions/function-shadow-container.html)
 [[(source)]](https://github.com/web-platform-tests/wpt/blob/master/css/css-mixins/functions/function-shadow-container.html)
- [function-shadow.html](https://wpt.fyi/results/css/css-mixins/functions/function-shadow.html "css/css-mixins/functions/function-shadow.html")
 [[(live
 test)]](http://wpt.live/css/css-mixins/functions/function-shadow.html)
 [[(source)]](https://github.com/web-platform-tests/wpt/blob/master/css/css-mixins/functions/function-shadow.html)

A [comma-containing
value](https://drafts.csswg.org/css-values-5/#free-form-productions) can be passed as a single argument by wrapping the
value in curly braces, ``:

```
@function --max-plus-x(--list, --x) {
 result: calc(max(var(--list)) + var(--x));
}
div {
 width: --max-plus-x({ 1px, 7px, 2px }, 3px); /* 10px */
}
```

In the following, `--foo()` is in a cycle with itself:

```
@function --foo(--x) {
 result: --foo(10);
}
```

Similarly, `--bar()` is in a cycle with
itself, even though the local variable `--x` is never referenced by
[result](#descdef-function-result):

```
@function --bar() {
 --x: --bar();
 result: 1;
}
```

However, `--baz()` is not in a cycle
with itself here, since we never evaluate the `result` declaration within the `@media` rule:

```
@function --baz(--x) {
 @media (unknown-feature) {
 result: --baz(42);
 }
 result: 1;
}
```

The function `--baz()` is not in a cycle in the example below: even though
`var(--x)` and `var(--y)` appear in the function body, they refer to a
[function
parameter](#custom-function-function-parameter) and [local
variable](#local-variables),
respectively. The [custom
properties](https://drafts.csswg.org/css-variables-2/#custom-property) `--x` and
`--y` both reference
`--baz()`, but that's fine: those
[custom properties] are not referenced
within `--baz()`.

```
@function --baz(--x) {
 --y: 10px;
 result: calc(var(--x) + var(--y));
}

div {
 --x: --baz(1px);
 --y: --baz(2px);
 width: var(--x); /* 11px */
 height: var(--y); /* 12px */
}
```

### 3.1. Evaluating Custom Functions

[Custom functions](#custom-function) are evaluated by, essentially, pretending their
function body is a [style
rule](https://drafts.csswg.org/css-syntax-3/#style-rule) being applied to a hypothetical element, resolving
styles as normal, and then returning the value of the
[result](#descdef-function-result) descriptor on that hypothetical element.
The hypothetical element \"inherits\" the values of all custom
properties as if it were a child of its [calling
context](#calling-context),
with its [function
parameters](#custom-function-function-parameter) overriding \"inherited\" custom properties of the same
name.

To [evaluate a custom function] `custom function`,
given a [calling context](#calling-context) `calling context` and a list of CSS values
`arguments`, returning a CSS value:

1. Let `substitution context` be a [substitution
 context](https://drafts.csswg.org/css-values-5/#substitution-context) containing «\"function\",
 `custom function`».

 Due to
 [tree-scoping](https://drafts.csswg.org/css-shadow-1/#css-tree-scoped-name), the same function name may appear multiple times
 on the stack while referring to different [custom
 functions](#custom-function). For this reason, the [custom
 function] itself is included in the
 [substitution
 context](https://drafts.csswg.org/css-values-5/#substitution-context), not just its name.

2. [Guard](https://drafts.csswg.org/css-values-5/#guarded) `substitution context` for the remainder
 of this algorithm. If `substitution context` is marked as
 [cyclic](https://drafts.csswg.org/css-values-5/#cyclic-substitution-contexts), return the [guaranteed-invalid
 value](https://drafts.csswg.org/css-variables-2/#guaranteed-invalid-value).

3. If the number of items in `arguments` is greater than the
 number of [function
 parameters](#custom-function-function-parameter) in `custom function`, return the
 [guaranteed-invalid
 value](https://drafts.csswg.org/css-variables-2/#guaranteed-invalid-value).

4. Let `registrations` be an initially empty set of [custom
 property
 registrations](https://drafts.css-houdini.org/css-properties-values-api-1/#custom-property-registration).

5. For each [function
 parameter](#custom-function-function-parameter) of `custom function`, create a [custom
 property
 registration](https://drafts.css-houdini.org/css-properties-values-api-1/#custom-property-registration) with the parameter's name, a syntax of the
 [parameter
 type](#custom-function-parameter-parameter-type), an inherit flag of \"true\", and no initial value.
 Add the registration to `registrations`.

6. If `custom function` has a [return
 type](#custom-function-return-type), create a [custom property
 registration](https://drafts.css-houdini.org/css-properties-values-api-1/#custom-property-registration) with the name \"result\" (violating the usual rules
 for what a registration's name can be), a syntax of the [return
 type], an inherit flag of
 \"false\", and no initial value. Add the registration to
 `registrations`.

7. Let `argument rule` be an initially empty [style
 rule](https://drafts.csswg.org/css-syntax-3/#style-rule).

8. For each [function
 parameter](#custom-function-function-parameter) of `custom function`:

 1. Let `arg value` be the value of the corresponding
 argument in `arguments`, or the [guaranteed-invalid
 value](https://drafts.csswg.org/css-variables-2/#guaranteed-invalid-value) if there is no corresponding argument.

 2. Let `default value` be the parameter's [default
 value](#custom-function-parameter-default-value).

 3. Add a [custom
 property](https://drafts.csswg.org/css-variables-2/#custom-property) to `argument rule` with a name of
 the parameter's name, and a value of
 [first-valid(`arg value`,
 `default value`)].

9. [Resolve function
 styles](#resolve-function-styles) using `custom function`,
 `argument rule`, `registrations`, and
 `calling context`. Let `argument styles` be
 the result.

10. Let `body rule` be the [function
 body](#custom-function-function-body) of `custom function`, as a [style
 rule](https://drafts.csswg.org/css-syntax-3/#style-rule).

11. For each [custom property
 registration](https://drafts.css-houdini.org/css-properties-values-api-1/#custom-property-registration) of `registrations` except the
 registration with the name \"result\", set its initial value to the
 corresponding value in `argument styles` and prepend a
 [custom
 property](https://drafts.csswg.org/css-variables-2/#custom-property) to `body rule` with the property name
 and value in `argument styles`.

12. [Resolve function
 styles](#resolve-function-styles) using `custom function`,
 `body rule`, `registrations`, and
 `calling context`. Let `body styles` be the
 result.

13. If `substitution context` is marked as a [cyclic
 substitution
 context](https://drafts.csswg.org/css-values-5/#cyclic-substitution-contexts), return the [guaranteed-invalid
 value](https://drafts.csswg.org/css-variables-2/#guaranteed-invalid-value).

 Nested [arbitrary substitution
 functions](https://drafts.csswg.org/css-values-5/#arbitrary-substitution-function) may have marked `substitution context`
 as
 [cyclic](https://drafts.csswg.org/css-values-5/#cyclic-substitution-contexts) at some point after step 2, for example when
 resolving
 [result](#descdef-function-result).

14. Return the value of the
 [result](#descdef-function-result) property in
 `body styles`.

- [dashed-function-cycles.html](https://wpt.fyi/results/css/css-mixins/functions/dashed-function-cycles.html "css/css-mixins/functions/dashed-function-cycles.html")
 [[(live
 test)]](http://wpt.live/css/css-mixins/functions/dashed-function-cycles.html)
 [[(source)]](https://github.com/web-platform-tests/wpt/blob/master/css/css-mixins/functions/dashed-function-cycles.html)
- [local-attr-substitution.html](https://wpt.fyi/results/css/css-mixins/functions/local-attr-substitution.html "css/css-mixins/functions/local-attr-substitution.html")
 [[(live
 test)]](http://wpt.live/css/css-mixins/functions/local-attr-substitution.html)
 [[(source)]](https://github.com/web-platform-tests/wpt/blob/master/css/css-mixins/functions/local-attr-substitution.html)
- [local-if-substitution.html](https://wpt.fyi/results/css/css-mixins/functions/local-if-substitution.html "css/css-mixins/functions/local-if-substitution.html")
 [[(live
 test)]](http://wpt.live/css/css-mixins/functions/local-if-substitution.html)
 [[(source)]](https://github.com/web-platform-tests/wpt/blob/master/css/css-mixins/functions/local-if-substitution.html)

To [resolve function styles], given a [custom
function](#custom-function)
`custom function`, a style rule `rule`, a set of
[custom property
registrations](https://drafts.css-houdini.org/css-properties-values-api-1/#custom-property-registration) `registrations`, and a [calling
context](#calling-context)
`calling context`, returning a set of
[computed](https://drafts.csswg.org/css-cascade-5/#computed-value) styles:

1. Create a \"hypothetical element\" `el` that acts as a
 child of `calling context`'s element. `el` is
 [featureless](https://drafts.csswg.org/selectors-4/#featureless), and only [custom
 properties](https://drafts.csswg.org/css-variables-2/#custom-property) and the
 [result](#descdef-function-result) descriptor apply to it.

2. Apply `rule` to `el` to the [specified
 value](https://drafts.csswg.org/css-cascade-5/#specified-value) stage, with the following changes:

 - Only the [custom property
 registrations](https://drafts.css-houdini.org/css-properties-values-api-1/#custom-property-registration) in `registrations` are visible; all
 other [custom
 properties](https://drafts.csswg.org/css-variables-2/#custom-property) are treated as unregistered.

 - The [inherited
 value](https://drafts.csswg.org/css-cascade-5/#inherited-value) of `calling context`'s property is the
 [guaranteed-invalid
 value](https://drafts.csswg.org/css-variables-2/#guaranteed-invalid-value).

 - On custom properties, the [CSS-wide
 keywords](https://drafts.csswg.org/css-values-4/#css-wide-keywords) have the following effects:

 [initial](https://drafts.csswg.org/css-cascade-5/#valdef-all-initial)
 : Resolves to the initial value of the custom property within
 `registrations`.

 [inherit](https://drafts.csswg.org/css-cascade-5/#valdef-all-inherit)

 : Resolves like an
 [inherit()](https://drafts.csswg.org/css-values-5/#funcdef-inherit) function with the custom property name
 as its one and only argument.

 This ensures that a [function
 parameter](#custom-function-function-parameter) defaulted to
 [inherit](https://drafts.csswg.org/css-cascade-5/#valdef-all-inherit) is reinterpreted using the local
 [parameter
 type](#custom-function-parameter-parameter-type).

 any other [CSS-wide keyword](https://drafts.csswg.org/css-values-4/#css-wide-keywords)
 : Resolves to the [guaranteed-invalid
 value](https://drafts.csswg.org/css-variables-2/#guaranteed-invalid-value).

 [initial](https://drafts.csswg.org/css-cascade-5/#valdef-all-initial) references the [custom property
 registration](https://drafts.css-houdini.org/css-properties-values-api-1/#custom-property-registration) created from the [function
 parameters](#custom-function-function-parameter), letting you \"reset\" a property to the passed
 value.
 [inherit](https://drafts.csswg.org/css-cascade-5/#valdef-all-inherit) inherits from the [calling
 context](#calling-context)'s element.\\

 On
 [result](#descdef-function-result), all [CSS-wide
 keywords](https://drafts.csswg.org/css-values-4/#css-wide-keywords) are left unresolved.

 [result:
 inherit](#descdef-function-result), for example, will cause the
 [\<dashed-function\>](#typedef-dashed-function) to *evaluate to* the
 [inherit](https://drafts.csswg.org/css-cascade-5/#valdef-all-inherit) keyword, similar to [var(\--unknown,
 inherit)].

 - For a given [custom
 property](https://drafts.csswg.org/css-variables-2/#custom-property) `prop`, during [property
 replacement](https://drafts.csswg.org/css-values-5/#property-replacement) for that property, the [substitution
 context](https://drafts.csswg.org/css-values-5/#substitution-context) also includes `custom function`. In
 other words, the [substitution
 context] is «\"property\",
 `prop`'s name, `custom function`»

 Due to dynamic scoping, the same property name
 may appear multiple times on the stack while referring to
 different [custom
 properties](https://drafts.csswg.org/css-variables-2/#custom-property). For this reason, the [custom
 function](#custom-function) itself is included in the [substitution
 context](https://drafts.csswg.org/css-values-5/#substitution-context), not just its name.

3. Determine the [computed
 value](https://drafts.csswg.org/css-cascade-5/#computed-value) of all [custom
 properties](https://drafts.csswg.org/css-variables-2/#custom-property) and the
 [result](#descdef-function-result) \"property\" on `el`, as
 defined in [CSS Properties and Values API 1 § 2.4 Computed
 Value-Time
 Behavior](https://drafts.css-houdini.org/css-properties-values-api-1/#calculation-of-computed-values),
 with changes from the previous step, and the following:

 - Aside from references to [custom
 properties](https://drafts.csswg.org/css-variables-2/#custom-property) (which use the values on `el` as
 normal) and numbers/percentages (which are left unresolved in
 custom properties, as normal), all values which would normally
 refer to the element being styled instead refer to
 `calling context`'s [root
 element](#calling-context-root-element).

 For example,
 [attr()](https://drafts.csswg.org/css-values-5/#funcdef-attr) in a property, or
 [\@container](https://drafts.csswg.org/css-conditional-5/#at-ruledef-container) queries in the rule.

4. Return `el`'s styles.

 Only [custom
 properties](https://drafts.csswg.org/css-variables-2/#custom-property) and the
 [result](#descdef-function-result) descriptor will be used from these
 styles.

## 4. Execution Model of Custom Functions

Like the rest of CSS, [custom
functions](#custom-function)
adhere to a declarative model.

The [local variable](#local-variables) descriptors and
[result](#descdef-function-result) descriptor can appear in any order, and
may be provided multiple times. If this happens, then declarations
appearing later win over earlier ones.

```
@function --mypi() {
 result: 3;
 result: 3.14;
}
```

The value of the
[result](#descdef-function-result) descriptor of `--mypi` is `3.14`.

```
@function --circle-area(--r) {
 result: calc(pi * var(--r2));
 --r2: var(--r) * var(--r);
}
```

[Local variable](#local-variables) descriptors may appear before or after they are
referenced.

### 4.1. Conditional Rules

A [conditional group
rule](https://drafts.csswg.org/css-conditional-3/#conditional-group-rule) that appears within a
[\@function](#at-ruledef-function) becomes a [nested group
rule](https://drafts.csswg.org/css-nesting-1/#nested-group-rules), with the additional restriction that only descriptors
allowed within [\@function] are
allowed within the [nested group rule].

[Conditional group
rules](https://drafts.csswg.org/css-conditional-3/#conditional-group-rule) within
[\@function](#at-ruledef-function) are
[processed](https://drafts.csswg.org/css-conditional-3/#processing) as
normal, acting as if the contents of the rule were present at the
[conditional group rule]'s location
when the condition is true, or acting as if nothing exists at that
location otherwise.

Tests

- [function-conditionals.html](https://wpt.fyi/results/css/css-mixins/functions/function-conditionals.html "css/css-mixins/functions/function-conditionals.html")
 [[(live
 test)]](http://wpt.live/css/css-mixins/functions/function-conditionals.html)
 [[(source)]](https://github.com/web-platform-tests/wpt/blob/master/css/css-mixins/functions/function-conditionals.html)
- [function-container-dynamic.html](https://wpt.fyi/results/css/css-mixins/functions/function-container-dynamic.html "css/css-mixins/functions/function-container-dynamic.html")
 [[(live
 test)]](http://wpt.live/css/css-mixins/functions/function-container-dynamic.html)
 [[(source)]](https://github.com/web-platform-tests/wpt/blob/master/css/css-mixins/functions/function-container-dynamic.html)
- [function-container-self.html](https://wpt.fyi/results/css/css-mixins/functions/function-container-self.html "css/css-mixins/functions/function-container-self.html")
 [[(live
 test)]](http://wpt.live/css/css-mixins/functions/function-container-self.html)
 [[(source)]](https://github.com/web-platform-tests/wpt/blob/master/css/css-mixins/functions/function-container-self.html)
- [function-container-style.html](https://wpt.fyi/results/css/css-mixins/functions/function-container-style.html "css/css-mixins/functions/function-container-style.html")
 [[(live
 test)]](http://wpt.live/css/css-mixins/functions/function-container-style.html)
 [[(source)]](https://github.com/web-platform-tests/wpt/blob/master/css/css-mixins/functions/function-container-style.html)
- [function-layer.html](https://wpt.fyi/results/css/css-mixins/functions/function-layer.html "css/css-mixins/functions/function-layer.html")
 [[(live
 test)]](http://wpt.live/css/css-mixins/functions/function-layer.html)
 [[(source)]](https://github.com/web-platform-tests/wpt/blob/master/css/css-mixins/functions/function-layer.html)
- [function-media-dynamic.html](https://wpt.fyi/results/css/css-mixins/functions/function-media-dynamic.html "css/css-mixins/functions/function-media-dynamic.html")
 [[(live
 test)]](http://wpt.live/css/css-mixins/functions/function-media-dynamic.html)
 [[(source)]](https://github.com/web-platform-tests/wpt/blob/master/css/css-mixins/functions/function-media-dynamic.html)

```
@function --suitable-font-size() {
 result: 16px;
 @media (width > 1000px) {
 result: 20px;
 }
}
```

The value of the
[result](#descdef-function-result) descriptor is `20px` if the media query's condition is true, and
`16px` otherwise.

Note that due to the execution model,
\"early return\" is not possible within a
[\@function](#at-ruledef-function):

```
@function --suitable-font-size() {
 @media (width > 1000px) {
 result: 20px;
 }
 result: 16px;
}
```

The value of the
[result](#descdef-function-result) descriptor is always `16px` in the above example.

[Local
variables](#local-variables)
are also valid within conditional rules:

```
@function --suitable-font-size() {
 --size: 16px;
 @media (width > 1000px) {
 --size: 20px;
 }
 result: var(--size);
}
```

## 5. Defining Mixins

A [mixin](#mixin) is in many ways
similar to a [custom
function](#custom-function),
but rather than extending/upgrading [custom
properties](https://drafts.csswg.org/css-variables-2/#custom-property), [mixins] extend/upgrade [nested style
rules](https://drafts.csswg.org/css-nesting-1/#nested-style-rule), making them reusable and customizable with arguments.

Tests

- [mixin-basic.html](https://wpt.fyi/results/css/css-mixins/mixins/mixin-basic.html "css/css-mixins/mixins/mixin-basic.html")
 [[(live
 test)]](http://wpt.live/css/css-mixins/mixins/mixin-basic.html)
 [[(source)]](https://github.com/web-platform-tests/wpt/blob/master/css/css-mixins/mixins/mixin-basic.html)
- [mixin-declarations.html](https://wpt.fyi/results/css/css-mixins/mixins/mixin-declarations.html "css/css-mixins/mixins/mixin-declarations.html")
 [[(live
 test)]](http://wpt.live/css/css-mixins/mixins/mixin-declarations.html)
 [[(source)]](https://github.com/web-platform-tests/wpt/blob/master/css/css-mixins/mixins/mixin-declarations.html)
- [mixin-parsing.html](https://wpt.fyi/results/css/css-mixins/mixins/mixin-parsing.html "css/css-mixins/mixins/mixin-parsing.html")
 [[(live
 test)]](http://wpt.live/css/css-mixins/mixins/mixin-parsing.html)
 [[(source)]](https://github.com/web-platform-tests/wpt/blob/master/css/css-mixins/mixins/mixin-parsing.html)
- [mixin-shadow-dom.html](https://wpt.fyi/results/css/css-mixins/mixins/mixin-shadow-dom.html "css/css-mixins/mixins/mixin-shadow-dom.html")
 [[(live
 test)]](http://wpt.live/css/css-mixins/mixins/mixin-shadow-dom.html)
 [[(source)]](https://github.com/web-platform-tests/wpt/blob/master/css/css-mixins/mixins/mixin-shadow-dom.html)

For example, the following code sets
up a mixin applying all the properties you need for a \"gradient text\"
effect, including guarding it with [supports
queries](https://drafts.csswg.org/css-conditional-3/#supports-queries):

```
@mixin --gradient-text(
 --from <color>: mediumvioletred,
 --to <color>: teal,
 --angle: to bottom right,
) {
 @private {
 --gradient: linear-gradient(var(--angle), var(--from), var(--to));
 }
 color: var(--from, var(--to));

 @supports (background-clip: text) or (-webkit-background-clip: text) {
 background: var(--gradient, var(--from));
 color: transparent;
 -webkit-background-clip: text;
 background-clip: text;
 }
}

h1 {
 @apply --gradient-text(pink, powderblue);
}
```

Note that this example also uses a [private
property](#private-property)
[\--gradient], which is accessible inside the mixin's rule to aid
in readability, but won't pollute the element's actual styles.

This is roughly equivalent to writing a [nested style
rule](https://drafts.csswg.org/css-nesting-1/#nested-style-rule) literally into the \`h1\` styles:

```
h1 {
 --from: pink;
 --to: powderblue;
 --angle: to bottom right;
 color: var(--from, var(--to));
 --gradient: linear-gradient(var(--angle), var(--from), var(--to));

 @supports (background-clip: text) or (-webkit-background-clip: text) {
 background: var(--gradient, var(--from));
 color: transparent;
 -webkit-background-clip: text;
 background-clip: text;
 }
}
```

(except that none of those custom properties actually show up in the
element's styles)

The entire
[\@mixin](#at-ruledef-mixin) feature is experimental and under active development,
and is much less stable than
[\@function](#at-ruledef-function). Expect things to change frequently for now.

### [5.1. ][ The [\@mixin] rule]
The [\@mixin](#at-ruledef-mixin) rule defines a [mixin], and consists of a name, a list of [mixin
parameters](#mixin-args), and a
[mixin body](#mixin-body).
(Identical to
[\@function](#at-ruledef-function), save that it lacks a [return
type](#custom-function-return-type), and that the parameter list and enclosing parentheses
are optional.)

```
<@mixin> = @mixin [<function-token> <function-parameter>#? ,? ) | <ident-token> ]
{
 <block-contents>
}
```

Tests

- [mixin-media-query-invalidation-2.html](https://wpt.fyi/results/css/css-mixins/mixins/mixin-media-query-invalidation-2.html "css/css-mixins/mixins/mixin-media-query-invalidation-2.html")
 [[(live
 test)]](http://wpt.live/css/css-mixins/mixins/mixin-media-query-invalidation-2.html)
 [[(source)]](https://github.com/web-platform-tests/wpt/blob/master/css/css-mixins/mixins/mixin-media-query-invalidation-2.html)
- [mixin-media-query-invalidation.html](https://wpt.fyi/results/css/css-mixins/mixins/mixin-media-query-invalidation.html "css/css-mixins/mixins/mixin-media-query-invalidation.html")
 [[(live
 test)]](http://wpt.live/css/css-mixins/mixins/mixin-media-query-invalidation.html)
 [[(source)]](https://github.com/web-platform-tests/wpt/blob/master/css/css-mixins/mixins/mixin-media-query-invalidation.html)
- [mixin-parameters.html](https://wpt.fyi/results/css/css-mixins/mixins/mixin-parameters.html "css/css-mixins/mixins/mixin-parameters.html")
 [[(live
 test)]](http://wpt.live/css/css-mixins/mixins/mixin-parameters.html)
 [[(source)]](https://github.com/web-platform-tests/wpt/blob/master/css/css-mixins/mixins/mixin-parameters.html)

 Like
[\@function](#at-ruledef-function), a single trailing comma can be put at the end of the
argument list.

The [mixin body](#mixin-body) is
parsed as if it were a [nested declarations
rule](https://drafts.csswg.org/css-nesting-1/#nested-declarations-rule).

A [\@mixin](#at-ruledef-mixin) rule cannot be a [nested group
rule](https://drafts.csswg.org/css-nesting-1/#nested-group-rules); it is invalid within the body of a [style
rule](https://drafts.csswg.org/css-syntax-3/#style-rule).

#### 5.1.1. The Mixin Prelude

The
[\<function-token\>](https://drafts.csswg.org/css-syntax-3/#typedef-function-token) or
[\<ident-token\>](https://drafts.csswg.org/css-syntax-3/#typedef-ident-token) production must start with two dashes
(U+002D HYPHEN-MINUS), similar to
[\<dashed-ident\>](https://drafts.csswg.org/css-values-4/#typedef-dashed-ident), or else the definition is invalid.

The name of the resulting [mixin](#mixin) is given by the name of the
[\<function-token\>](https://drafts.csswg.org/css-syntax-3/#typedef-function-token) or
[\<ident-token\>](https://drafts.csswg.org/css-syntax-3/#typedef-ident-token). The optional [mixin
parameters](#mixin-args) are given
by the
[\<function-parameter\>](#typedef-function-parameter) values (defaulting to an empty set).

If an
[\<ident-token\>](https://drafts.csswg.org/css-syntax-3/#typedef-ident-token) is used, it is equivalent to a
[\<function-token\>](https://drafts.csswg.org/css-syntax-3/#typedef-function-token) followed by an empty parameter list.

The name of a [\@mixin](#at-ruledef-mixin) rule is a [tree-scoped
name](https://drafts.csswg.org/css-shadow-1/#css-tree-scoped-name). If more than one [\@mixin] exists for a given name, then the rule in the stronger cascade
layer wins, and rules defined later win within the same layer.

If the [mixin parameters](#mixin-args) contain the same
[\<custom-property-name\>](https://drafts.csswg.org/css-variables-2/#typedef-custom-property-name) more than once, then the
[\@mixin](#at-ruledef-mixin) rule is invalid.

If a [mixin parameter](#mixin-args) has both a [default
value](#custom-function-parameter-default-value) and a [parameter
type](#custom-function-parameter-parameter-type) then the default value must parse successfully
according to that parameter type's syntax. Otherwise, the
[\@mixin](#at-ruledef-mixin) rule is invalid.

#### 5.1.2. The Mixin Body

The body of a [mixin](#mixin) is parsed
as a [nested declarations
rule](https://drafts.csswg.org/css-nesting-1/#nested-declarations-rule); it accepts properties, [conditional group
rules](https://drafts.csswg.org/css-conditional-3/#conditional-group-rule), and [nested style
rules](https://drafts.csswg.org/css-nesting-1/#nested-style-rule), just like an ordinary [style
rule](https://drafts.csswg.org/css-syntax-3/#style-rule) would. In particular, further [mixins]
can be invoked.

[\@layer](https://drafts.csswg.org/css-cascade-5/#at-ruledef-layer) is not valid within a [mixin
body](#mixin-body). The contents
of any [\@layer] within a [mixin
body] are dropped when the
[mixin](#mixin) is applied. [This is to
leave room to allow
[\@layer](https://drafts.csswg.org/css-cascade-5/#at-ruledef-layer) within a [mixin](#mixin) in a future level.]

In addition to everything normally valid in a [style
rule](https://drafts.csswg.org/css-syntax-3/#style-rule), the [mixin body](#mixin-body) can contain one or more
[\@contents](#at-ruledef-contents) rules, allowing a passed-in [contents
block](#contents-block) to be
substituted in.

Tests

- [mixin-conditionals.html](https://wpt.fyi/results/css/css-mixins/mixins/mixin-conditionals.html "css/css-mixins/mixins/mixin-conditionals.html")
 [[(live
 test)]](http://wpt.live/css/css-mixins/mixins/mixin-conditionals.html)
 [[(source)]](https://github.com/web-platform-tests/wpt/blob/master/css/css-mixins/mixins/mixin-conditionals.html)
- [mixin-layers.html](https://wpt.fyi/results/css/css-mixins/mixins/mixin-layers.html "css/css-mixins/mixins/mixin-layers.html")
 [[(live
 test)]](http://wpt.live/css/css-mixins/mixins/mixin-layers.html)
 [[(source)]](https://github.com/web-platform-tests/wpt/blob/master/css/css-mixins/mixins/mixin-layers.html)
- [mixin-locals.html](https://wpt.fyi/results/css/css-mixins/mixins/mixin-locals.html "css/css-mixins/mixins/mixin-locals.html")
 [[(live
 test)]](http://wpt.live/css/css-mixins/mixins/mixin-locals.html)
 [[(source)]](https://github.com/web-platform-tests/wpt/blob/master/css/css-mixins/mixins/mixin-locals.html)

### 5.2. Arguments and Local Variables

A [mixin's](#mixin)
[parameters](#mixin-args) define
[private properties](#private-property) in the [mixin body](#mixin-body), set to the value passed for the argument. As usual for
[private properties], these are accessible
using
[var()](https://drafts.csswg.org/css-variables-2/#funcdef-var), and shadow any same-named [custom
properties](https://drafts.csswg.org/css-variables-2/#custom-property) that might otherwise exist on the element. See [§ 5.5
Evaluating Mixins](#evaluating-mixins) for details on this behavior.

For example, the following mixin use:

```
@mixin --shadowed-values(--color2: green, --color3: green) {
 @private { --color3: blue; }
 background: linear-gradient(var(--color1), var(--color2), var(--color3));
}
p {
 --color1: red;
 --color2: red;
 --color3: red;
 @apply --shadowed-values();
}
```

will produce a [linear-gradient(red, green, blue)] value, taking
[\--color-1] from the outside (since nothing overrides it),
[\--color2] from the [mixin
parameter](#mixin-args)
(overriding the value from the element), and [\--color3] from the
[private property](#private-property) in the [mixin body](#mixin-body) (overriding both the value from the element and the
[mixin parameter] of that name).

Because they're built on [private
properties](#private-property), [mixin parameters](#mixin-args) share the same potentially confusing weakness: all
mentions of the [private property] name in
the [mixin body](#mixin-body) are
rewritten to a unique private name, but the *value* is only visible to
the applying element and its descendants. Using a nested rule with a
selector that selects non-descendants, like [& + \*] which grabs
the element's following sibling, can style elements that won't actually
see the passed argument value. For example, in the following code:

```
@mixin --only-descs(--arg) {
 color: var(--arg);
 & + * { color: var(--arg, red); }
}
.foo {
 @apply --only-descs(green);
}
```

The [.foo] element will get [color:
green](https://drafts.csswg.org/css-color-4/#propdef-color), from the passed argument value, but its
following sibling will get [color: red],
as it doesn't see the [private
property](#private-property)
value and instead triggers fallback.

Make sure, if you're styling non-descendants in a mixin, not to rely on
any [mixin parameters](#mixin-args) in those styles.

 Even if the same [mixin](#mixin) is applied on a parent and a child, each application of
the [mixin] creates a unique set of styles with their
own [private properties](#private-property), so the child's sibling won't see the parent's
[\--arg] [private property].

### [5.3. ][ The [\@contents] Rule]
In addition to accepting arguments passed by the
[\<dashed-function\>](#typedef-dashed-function) in the
[\@apply](#at-ruledef-apply) rule, a [mixin](#mixin) can accept a [contents block]. Any mixin can be passed a
[contents block](#contents-block), by giving the [\@apply] rule invoking the mixin a block.

This allows the invoker of the [mixin](#mixin) to pass an entire style block, which the
[mixin] can then substitute into itself. This is
useful, for example, if the [mixin] handles some
common conditions for the author, and substitutes the [contents
block](#contents-block) into a
predefined
[\@media](https://drafts.csswg.org/css-conditional-3/#at-ruledef-media) or
[\@container](https://drafts.csswg.org/css-conditional-5/#at-ruledef-container) rule.

The syntax of a
[\@contents](#at-ruledef-contents) at-rule is:

```
<@contents> = @contents [ { <declaration-list> } ]?
```

Tests

- [contents-nested-declarations-fallback.html](https://wpt.fyi/results/css/css-mixins/mixins/contents-nested-declarations-fallback.html "css/css-mixins/mixins/contents-nested-declarations-fallback.html")
 [[(live
 test)]](http://wpt.live/css/css-mixins/mixins/contents-nested-declarations-fallback.html)
 [[(source)]](https://github.com/web-platform-tests/wpt/blob/master/css/css-mixins/mixins/contents-nested-declarations-fallback.html)
- [contents-nested-declarations.html](https://wpt.fyi/results/css/css-mixins/mixins/contents-nested-declarations.html "css/css-mixins/mixins/contents-nested-declarations.html")
 [[(live
 test)]](http://wpt.live/css/css-mixins/mixins/contents-nested-declarations.html)
 [[(source)]](https://github.com/web-platform-tests/wpt/blob/master/css/css-mixins/mixins/contents-nested-declarations.html)
- [contents-rule.html](https://wpt.fyi/results/css/css-mixins/mixins/contents-rule.html "css/css-mixins/mixins/contents-rule.html")
 [[(live
 test)]](http://wpt.live/css/css-mixins/mixins/contents-rule.html)
 [[(source)]](https://github.com/web-platform-tests/wpt/blob/master/css/css-mixins/mixins/contents-rule.html)

That is, it is either an *empty* statement ended immediately by a
semicolon, or a [fallback block] treated as a [nested declarations
rule](https://drafts.csswg.org/css-nesting-1/#nested-declarations-rule). The empty statement form behaves identically to
passing an empty block.

- If the [\@apply](#at-ruledef-apply) rule invoking the [mixin](#mixin) passed a [contents
 block](#contents-block), the
 [\@contents](#at-ruledef-contents) is replaced with the [contents
 block], treating it as a [nested
 declarations
 rule](https://drafts.csswg.org/css-nesting-1/#nested-declarations-rule).

- Otherwise (if the
 [\@apply](#at-ruledef-apply) rule did not pass a [contents
 block](#contents-block)),
 the [\@contents](#at-ruledef-contents) rule is replaced with its [fallback
 block](#fallback-block),
 treating it as a [nested declarations
 rule](https://drafts.csswg.org/css-nesting-1/#nested-declarations-rule).

Outside of a [mixin body](#mixin-body), the
[\@contents](#at-ruledef-contents) rule is invalid and ignored.

 It's valid for an
[\@apply](#at-ruledef-apply) rule to pass a [contents
block](#contents-block), but
the mixin not use it.

For example, the following mixins
abstracts the cases that the page would consider to be appropriate for a
\"single column\" layout, allowing the rest of the page to handle the
case without worrying about the details, so the conditions can be
adjusted in the future if necessary:

```
@mixin --one-column() {
 @media (width <= 800px) {
 @contents;
 }
}
@mixin --two-column() {
 @media (width > 800px) {
 @contents;
 }
}
body {
 @apply --one-column {
 display: flex;
 flex-flow: column;
 }
 @apply --two-column {
 display: grid;
 grid-template-columns: 60px 60px;
 }
}
```

### [5.4. ][ The [\@apply] Rule]
The [\@apply](#at-ruledef-apply) rule applies a [mixin](#mixin), causing it to substitute into the rule in place of the
[\@apply] rule itself.

Its grammar is:

```
<@apply> = @apply [ <dashed-ident> | <dashed-function> ] [ { <declaration-list> } ]?;
```

Tests

- [apply-top-level.html](https://wpt.fyi/results/css/css-mixins/mixins/apply-top-level.html "css/css-mixins/mixins/apply-top-level.html")
 [[(live
 test)]](http://wpt.live/css/css-mixins/mixins/apply-top-level.html)
 [[(source)]](https://github.com/web-platform-tests/wpt/blob/master/css/css-mixins/mixins/apply-top-level.html)
- [apply-within-mixin.html](https://wpt.fyi/results/css/css-mixins/mixins/apply-within-mixin.html "css/css-mixins/mixins/apply-within-mixin.html")
 [[(live
 test)]](http://wpt.live/css/css-mixins/mixins/apply-within-mixin.html)
 [[(source)]](https://github.com/web-platform-tests/wpt/blob/master/css/css-mixins/mixins/apply-within-mixin.html)

The [\@apply](#at-ruledef-apply)
[\<dashed-function\>](#typedef-dashed-function) syntax has the same
whitespace-trimming behavior as [custom
functions](#custom-function), and the same treatment of a final trailing comma.

For example, a
[mixin](#mixin) can be applied in any
of these ways:

```
.foo {
 @apply --one;
 /* Invokes the --one mixin, with no arguments or contents. */

 @apply --two(blue);
 /* Invokes --two with one argument, and no contents. */

 @apply --three {color: red;}
 /* Invokes --three with no arguments, but with contents. */

 @apply --four(blue) {color: red;}
 /* Invokes --four with both an argument and contents. */
}
```

The [\@apply](#at-ruledef-apply) rule is only valid in the body of a [style
rule](https://drafts.csswg.org/css-syntax-3/#style-rule) or [nested group
rule](https://drafts.csswg.org/css-nesting-1/#nested-group-rules); using it in any other context causes it to be invalid
and ignored.

[\@apply](#at-ruledef-apply) rules are processed *before* any styles are applied,
as they effectively modify the stylesheet itself. (Similar, in effect,
to how [conditional group
rules](https://drafts.csswg.org/css-conditional-3/#conditional-group-rule) adjust which properties and rules are active in a
stylesheet before styles are applied.)

The [\@apply](#at-ruledef-apply) rule applies the [mixin](#mixin) named by the
[\<dashed-ident\>](https://drafts.csswg.org/css-values-4/#typedef-dashed-ident) or the
[\<dashed-function\>](#typedef-dashed-function)'s name. If no such
[mixin] exists, the
[\@apply] does nothing.

If passed a
[\<dashed-function\>](#typedef-dashed-function), the arguments passed to the
[\<dashed-function\>]
are mapped to the [mixin's](#mixin)
arguments; if more arguments are passed than the length of the
[mixin's] argument list, the
[\@apply](#at-ruledef-apply) application does nothing. (Passing too few arguments
is fine; the missing arguments take their default values instead.) A
[\<dashed-ident\>](https://drafts.csswg.org/css-values-4/#typedef-dashed-ident) passes no arguments. (That is,
[\@apply \--foo;] is identical to [\@apply \--foo();].)

If the [\@apply](#at-ruledef-apply) rule has a
[\<declaration-list\>](https://drafts.csswg.org/css-syntax-3/#typedef-declaration-list) block, that block is passed as the
[mixin](#mixin)'s [contents
block](#contents-block).

Applying a mixin without arguments, or
with an empty argument list, is identical. That is, these two
invocations do exactly the same thing:

```
.foo {
 @apply --no-args;
}
.bar {
 @apply --no-args();
}
```

Passing a [contents block](#contents-block) is *not* the same; omitting the block entirely triggers
[\@contents](#at-ruledef-contents) fallback, while passing an empty block will
substitute the empty block:

```
@mixin --just-contents() {
 @contents { color: red; }
 /* `color: red` is the fallback content */
}

.foo {
 @apply --just-contents;
 /* fallback, substitutes with `color: red;` */
}
.bar {
 @apply --just-contents ;
 /* substitutes with nothing at all */
}
```

### 5.5. Evaluating Mixins

TODO rewrite to use the new
[\@private](#private) concepts.

At a high level, [mixins](#mixin) are
applied by substituting their contents at the location they're
[\@apply](#at-ruledef-apply)\'d.

Unfortunately, the exact mechanics of mixin substitution are somewhat
more complicated, to ensure that local references, variables, and other
concepts work in a \"natural\" way.

When a [mixin](#mixin) is applied, the
[\@apply](#at-ruledef-apply) rule referencing it is replaced with the [mixin
result], with each property value in the [mixin
result] having its value replaced by an anonymous [custom
function](#custom-function)
with the following properties:

- The [function
 parameters](#custom-function-function-parameter) are identical to the [mixin
 parameters](#mixin-args). (The
 function's invocation has some adjustments; see below.)

- The [function
 body](#custom-function-function-body) is identical to the [mixin
 body](#mixin-body), minus any
 [\@result] rules, plus a
 [result](#descdef-function-result) descriptor containing the
 original value of the property this anonymous function is replacing.

Additionally, the arguments passed to the mixin are evaluated and stored
on the [\@apply](#at-ruledef-apply)\'d element, to ensure they obtain the \"expected\"
value from that element, rather than unexpectedly evaluating in a
descendant element's context:

- For every [mixin parameter](#mixin-args), a custom property is added to the top level of the
 [mixin result], with a [hygienic name] and a
 value of the corresponding [\@apply()] argument. This custom
 property is *unobservable* to the page; it only exists for UA
 purposes.

 Also, a [custom property
 registration](https://drafts.css-houdini.org/css-properties-values-api-1/#custom-property-registration) with that name, a syntax of the [parameter
 type](#custom-function-parameter-parameter-type), an inherit flag of \"true\", and no initial value,
 is added to the tree of that element.

- Each anonymous function invocation has its arguments set to
 [var()](https://drafts.csswg.org/css-variables-2/#funcdef-var) functions referring to the corresponding
 custom property name created in the previous bullet point.

For example, given the following
mixin:

```
@mixin --same-size(--size <length>) {
 @result {
 &, & > * {
 width: calc(10 * var(--size));
 }
 }
}
.parent {
 font-size: 10px;
 @apply --same-size(1em);
}
.parent > .child {
 font-size: 20px;
}
```

This will desugar into approximately:

```
@property --magic-arg1 {
 syntax: "<length>";
 inherits: true;
 /* initial-value: don't worry about it; */
}
@function --anonfunc1(--arg1) {
 result: calc(10 * var(--arg1));
}
@function --anonfunc2(--arg1) {
 result: calc(10 * var(--arg1));
}
.parent {
 font-size: 10px;
 --magic-arg1: 1em; /* resolves based on font-size here */
 width: --anonfunc1(var(--magic-arg1));
}
.parent > .child {
 font-size: 20px;
 width: --anonfunc2(var(--magic-arg1));
 /* --magic-arg1 is 10px, since it was resolved on the parent */
}
```

 In practice, this anonymous [custom
function](#custom-function)
can usually be completely hypothetical, and a direct substitution used
instead. It's required only to make variables and other element-relative
values resolve correctly.

When [mixins](#mixin) are nested (one invoked via
[\@apply](#at-ruledef-apply) inside the [\@result] of another), the
desugaring nests as well, in the obvious way. For example:

```
div {
 @apply --colorized-squish(tomato);
}

/* "wraps" an element in colored arrows */
@mixin --squish(--left-color <color>,
 --right-color <color>: var(--left-color)) {
 @result {
 &::before {
 content: "🡆";
 background-color: var(--left-color);
 }
 &::after {
 content: "🡄";
 background-color: var(--right-color);
 }
 }
}

/* colors the element, and auto-generates a border color
 and the "squish" colors from it */
@mixin --colorized-squish(--color <color>) {
 @result {
 background-color: var(--color);
 border: 2px solid oklch(from var(--color) calc(l - 0.1) c h);
 @apply --squish(oklch(from var(--color) calc(l - 0.3) c h),
 oklch(from var(--color) calc(l - 0.2) c h));
 }
}
```

This desugars in two steps, inside-out. First, the [\--squish()]
is unfolded into the [\--colorized-squish()] mixin:

```
div {
 @apply --colorized-squish(tomato);
}

@mixin --colorized-squish(--color <color>) {
 /* Lift the `@apply squish();` arguments out into local vars */
 --s-arg1: oklch(from var(--color) calc(l - 0.3) c h);
 --s-arg2: oklch(from var(--color) calc(l - 0.2) c h);
 @result {
 background-color: var(--color);
 border: 2px solid oklch(from var(--color) calc(l - 0.1) c h);
 /* Replace the `@apply --squish();` with its @result,
 transformed to wrap the property values in
 anonymous functions. */
 &::before {
 content: --s1(var(--s-arg1), var(--s-arg2));
 background-color: --s2(var(--s-arg1), var(--s-arg2));
 }
 &::after {
 content: --s3(var(--s-arg1), var(--s-arg2));
 background-color: --s4(var(--s-arg1), var(--s-arg2));
 }
 }
}
@function --s1(--left-color <color>,
 --right-color <color>: var(--left-color)) {
 result: "🡆";
}
@function --s2(--left-color <color>,
 --right-color <color>: var(--left-color)) {
 result: var(--left-color);
}
@function --s3(--left-color <color>,
 --right-color <color>: var(--left-color)) {
 result: "🡄";
}
@function --s4(--left-color <color>,
 --right-color <color>: var(--left-color)) {
 result: var(--right-color);
}
```

Then the [\--colorized-squish()] mixin is unfolded into the
[div] rule:

```
div {
 /* Lift the `@apply --colorized-squish();` argument out into a var */
 --cs-arg1: tomato;
 /* Replace the `@apply --colorized-squish();` with (part of)
 its @result, again with values wrapped in anonymous functions. */
 background-color: --cs1(var(--cs-arg1));
 border: --cs2(var(--cs-arg1));
 &::before {
 /* Note that --cs-arg1 is inherited here from div */
 content: --cs3(var(--cs-arg1));
 background-color: --cs4(var(--cs-arg1));
 }
 &::after {
 content: --cs5(var(--cs-arg1));
 background-color: --cs6(var(--cs-arg1));
 }
}
@function --cs1(--color <color>) {
 result: var(--color);
}
@function --cs2(--color <color>) {
 result: 2px solid oklch(from var(--color) calc(l - 0.1) c h);
}

/* These four generated functions all look identical, they
 just call into the correct generated function from
 --squish()'s unfolding. */
@function --cs3(--color <color>) {
 /* The --colorized-squish() local vars (created by the
 first desugaring) are turned into function local vars. */
 --s-arg1: oklch(from var(--color) calc(l - 0.3) c h);
 --s-arg2: oklch(from var(--color) calc(l - 0.2) c h);
 result: --s1(var(--s-arg1), var(--s-arg2));
}
@function --cs4(--color <color>) {
 --s-arg1: oklch(from var(--color) calc(l - 0.3) c h);
 --s-arg2: oklch(from var(--color) calc(l - 0.2) c h);
 result: --s2(var(--s-arg1), var(--s-arg2));
}
@function --cs5(--color <color>) {
 --s-arg1: oklch(from var(--color) calc(l - 0.3) c h);
 --s-arg2: oklch(from var(--color) calc(l - 0.2) c h);
 result: --s3(var(--s-arg1), var(--s-arg2));
}
@function --cs6(--color <color>) {
 --s-arg1: oklch(from var(--color) calc(l - 0.3) c h);
 --s-arg2: oklch(from var(--color) calc(l - 0.2) c h);
 result: --s4(var(--s-arg1), var(--s-arg2));
}

/* These are copied from the previous desugaring */
@function --s1(--left-color <color>,
 --right-color <color>: var(--left-color)) {
 result: "🡆";
}
@function --s2(--left-color <color>,
 --right-color <color>: var(--left-color)) {
 result: var(--left-color);
}
@function --s3(--left-color <color>,
 --right-color <color>: var(--left-color)) {
 result: "🡄";
}
@function --s4(--left-color <color>,
 --right-color <color>: var(--left-color)) {
 result: var(--right-color);
}
```

Note that all the custom property and function names are given short,
somewhat meaningful names here, for readability, but actually are
[hygienically renamed] and guaranteed to be unreferencable
by author code. Only the user agent ever sees or can use them, to do
this desugaring.

Desugaring outside-in

Equivalently, the mixins can be desugared outside-in, for the same
result:

```
/* Initial Code, same as main example */
div {
 @apply --colorized-squish(tomato);
}

/* "wraps" an element in colored arrows */
@mixin --squish(--left-color <color>,
 --right-color <color>: var(--left-color)) {
 @result {
 &::before {
 content: "🡆";
 background-color: var(--left-color);
 }
 &::after {
 content: "🡄";
 background-color: var(--right-color);
 }
 }
}

/* colors the element, and auto-generates a border color
 and the "squish" colors from it */
@mixin --colorized-squish(--color <color>) {
 @result {
 background-color: var(--color);
 border: 2px solid oklch(from var(--color) calc(l - 0.1) c h);
 @apply --squish(oklch(from var(--color) calc(l - 0.3) c h),
 oklch(from var(--color) calc(l - 0.2) c h));
 }
}

/* First desugar, unfolding --colorized-squish()*/

div {
 /* Pull out the --colorized-squish() argument */
 --cs-arg1: tomato;
 /* Swap the @apply with the --colorized-squish() @result,
 with values wrapped in anonymous functions. */
 background-color: --cs1(var(--cs-arg1));
 border: --cs2(var(--cs-arg1));
 /* The equivalent transform here is wrapping the
 @apply args in anonymous functions. */
 @apply --squish(--cs3(--cs-arg1),
 --cs4(--cs-arg1));
}
@function --cs1(--color <color>) {
 result: var(--color);
}
@function --cs2(--color <color>) {
 result: 2px solid oklch(from var(--color) calc(l - 0.1) c h);
}
@function --cs3(--color <color>) {
 result: oklch(from var(--color) calc(l - 0.3) c h);
}
@function --cs4(--color <color>) {
 result: oklch(from var(--color) calc(l - 0.2) c h);
}
@mixin --squish(--left-color <color>,
 --right-color <color>: var(--left-color)) {
 @result {
 &::before {
 content: "🡆";
 background-color: var(--left-color);
 }
 &::after {
 content: "🡄";
 background-color: var(--right-color);
 }
 }
}

/* Second desugar, unfolding --squish() */
div {
 --cs-arg1: tomato;
 background-color: --cs1(var(--cs-arg1));
 border: --cs1(var(--cs-arg1));
 /* Pull out the --squish() args now. */
 --s-arg1: --cs3(--cs-arg1);
 --s-arg2: --cs4(--cs-arg1);
 /* And swap the @apply with the --squish() @result,
 with values wrapped in anonymous functions. */
 &::before {
 content: --s1(var(--s-arg1), var(--s-arg2));
 background-color: --s2(var(--s-arg1), var(--s-arg2));
 }
 &::after {
 content: --s3(var(--s-arg1), var(--s-arg2));
 background-color: --s4(var(--s-arg1), var(--s-arg2));
 }
}
@function --cs1(--color <color>) {
 result: var(--color);
}
@function --cs2(--color <color>) {
 result: 2px solid oklch(from var(--color) calc(l - 0.1) c h);
}
@function --cs3(--color <color>) {
 result: oklch(from var(--color) calc(l - 0.3) c h);
}
@function --cs4(--color <color>) {
 result: oklch(from var(--color) calc(l - 0.2) c h);
}
@function --s1(--left-color <color>,
 --right-color <color>: var(--left-color)) {
 result: "🡆";
}
@function --s2(--left-color <color>,
 --right-color <color>: var(--left-color)) {
 result: var(--left-color);
}
@function --s3(--left-color <color>,
 --right-color <color>: var(--left-color)) {
 result: "🡄";
}
@function --s4(--left-color <color>,
 --right-color <color>: var(--left-color)) {
 result: var(--right-color);
}
```

The desugaring is slightly different in details, like the \--s-arg1/2
custom properties are stored on [div] rather than inside of the
functions, but because they're unobservable and [hygienically
renamed], the behavior is identical.

## 6. Private Custom Properties: the [\@private rule]
\"Temporary variables\" are a common tool in programming languages,
letting one give a name to an intermediate result, then use that name in
another value to make it easier to read. One *can* use [custom
properties](https://drafts.csswg.org/css-variables-2/#custom-property) for this purpose, but they're automatically exposed to
descendant elements on the page, and might clash with existing [custom
properties] used on the element, requiring
some degree of coordination between otherwise-independent usages.
[Mixins](#mixin) make this problem
even worse, since its [mixin
parameters](#mixin-args) are
exposed as [custom properties] for the
applying element and its descendants to use.

To address these use-cases, the [\@private](#private) rule can be nested inside of any [style
rule](https://drafts.csswg.org/css-syntax-3/#style-rule), and defines [private
properties](#private-property): a special kind of [custom
property](https://drafts.csswg.org/css-variables-2/#custom-property) which is only usable inside the same [style
rule] (and any [nested style
rules](https://drafts.csswg.org/css-nesting-1/#nested-style-rule)).

```
<@private> = @private { <declaration-rule-list> }
```

The [\@private](#private) rule
is only valid nested as a child of a [style
rule](https://drafts.csswg.org/css-syntax-3/#style-rule) or a [nested group
rule](https://drafts.csswg.org/css-nesting-1/#nested-group-rules). In any other context, it is invalid.

A [\@private](#private) rule
can only contain [custom
properties](https://drafts.csswg.org/css-variables-2/#custom-property), [nested group
rules](https://drafts.csswg.org/css-nesting-1/#nested-group-rules) (in which case it passes this same restriction to
*their* contents), and
[\@property](https://drafts.css-houdini.org/css-properties-values-api-1/#at-ruledef-property) rules (see [§ 6.1 Registering Private
Properties](#private-reg)). Any other contents are invalid and will be
ignored, but do not invalidate the [\@private]
rule itself.

When a [style
rule](https://drafts.csswg.org/css-syntax-3/#style-rule) contains any [\@private](#private) rules (including those nested in [nested group
rules](https://drafts.csswg.org/css-nesting-1/#nested-group-rules)), the set of [custom
properties](https://drafts.csswg.org/css-variables-2/#custom-property) they contain define the [style
rule's] [private property
names], a
[set](https://infra.spec.whatwg.org/#ordered-set) of [custom property] names.
Within the [style rule] (and any nested rules),
any [custom property] with that name is
actually a [private
property](#private-property), and any reference to a [custom
property] of that name (for example, with a
[var()](https://drafts.csswg.org/css-variables-2/#funcdef-var)) is a reference to the [private
property].

A [private property] is a special variant of a [custom
property](https://drafts.csswg.org/css-variables-2/#custom-property):

- It is considered to be a different property from any non-private
 [custom
 property](https://drafts.csswg.org/css-variables-2/#custom-property), even if they share the same name.

- Two [private
 properties](#private-property) with the same name are considered the same property
 if and only if they have the same nearest [style
 rule](https://drafts.csswg.org/css-syntax-3/#style-rule) ancestor that has their name in its [private property
 names](#private-property-names).

- It is not exposed to the page via any CSSOM APIs. (For example,
 [`CSSStyleDeclaration`](https://drafts.csswg.org/cssom-1/#cssstyledeclaration).[`getPropertyValue()`](https://drafts.csswg.org/cssom-1/#dom-cssstyledeclaration-getpropertyvalue) can't get its value, the [`CSSStyleDeclaration`](https://drafts.csswg.org/cssom-1/#cssstyledeclaration) enumeration won't contain them, etc.) It is only
 accessible to styles in the same [style
 rule](https://drafts.csswg.org/css-syntax-3/#style-rule) that defined them, or its nested rules.

Distinct [private
properties](#private-property) with the same name are, for all intents and purposes,
separate properties. They can exist together on a single element at the
same time, carry their own distinct values, etc.

 Because [private
properties](#private-property) are different from same-named [custom
properties](https://drafts.csswg.org/css-variables-2/#custom-property), [custom property
registrations](https://drafts.css-houdini.org/css-properties-values-api-1/#custom-property-registration) do not normally apply to them. (They apply to the
non-private [custom property], instead.) In
some cases, such as [mixin
parameters](#mixin-args), CSS can
still give them a [custom property
registration]. A
[\@property](https://drafts.css-houdini.org/css-properties-values-api-1/#at-ruledef-property) rule can also be used *directly inside* of a
[\@private](#private) rule,
creating a [custom property
registration] that applies to
that [private property]; see [§ 6.1
Registering Private Properties](#private-reg).

Applying a [mixin](#mixin) with
[\@apply](#at-ruledef-apply) effectively substitutes the mixin in-place, so a
[mixin] sees any [private
properties](#private-property) visible to the [style
rule](https://drafts.csswg.org/css-syntax-3/#style-rule) it's substituted into (if it doesn't override them with
its own [mixin parameters](#mixin-args) or [private properties]).

What about [custom
functions](#custom-function)? If they refer to a custom property not defined in the
function, should they see an outer [private
property](#private-property)? I'm inclined to say yes; extracting some styles to a
custom function should, generally, act identically to inlining them.

For example, in the following styles,
every [style
rule](https://drafts.csswg.org/css-syntax-3/#style-rule) is referring to the same [custom
property](https://drafts.csswg.org/css-variables-2/#custom-property):

```
section {
 --size: 2px;
 &, & > *, & > * > * {
 border-width: var(--size);
 }
}
section > h1 {
 --size: 4px;
}
section > h1 > small {
 --size: 3px;
}
```

As a result, the elements will have three different
[border-width](https://drafts.csswg.org/css-borders-4/#propdef-border-width)s.

If we changed that to use a [private
property](#private-property) in the first rule, however:

```
section {
 @private { --size: 2px; }
 &, & > *, & > * > * {
 border-width: var(--size);
 }
}
section > h1 {
 --size: 4px;
}
section > h1 > small {
 --size: 3px;
}
```

Within the first [section] rule and its nested rules,
[\--size] is a [private
property](#private-property), and the [var(\--size)] refers to the [private
property]. In the later, non-nested rules,
[\--size] is a normal [custom
property](https://drafts.csswg.org/css-variables-2/#custom-property), independent of the [private
property] from the first rule, so setting
it to other values won't affect the first usage. Instead, it's roughly
equivalent to:

```
section {
 --f7bd60b7: 2px;
 border-width: var(--f7bd60b7);
}
section > h1 {
 --size: 4px;
 border-width: var(--f7bd60b7);
}
section > h1 > small {
 --size: 3px;
 border-width: var(--f7bd60b7);
}
```

All three elements end up with identical
[border-width](https://drafts.csswg.org/css-borders-4/#propdef-border-width) values of [2px].

 While [private
properties](#private-property) ensure that elements and their descendants can't
accidentally have their variables overwritten by accidental collisions,
they're still evaluated as normal for properties, which can interact
with other properties set in other style rules.

For example, in the following variant
of the previous example:

```
section {
 font-size: 10px;
 @private { --size: .2em; }
 &, & > *, & > * > * {
 border-width: var(--size);
 }
}
section > h1 {
 font-size: 20px;
}
section > h1 > small {
 font-size: 15px;
}
```

The styles are roughly equivalent to:

```
section {
 font-size: 10px;
 border-width: .2em;
}
section > h1 {
 font-size: 20px;
 border-width: .2em;
}
section > h1 > small {
 font-size: 15px;
 border-width: .2em;
}
```

Which will give three different
[border-width](https://drafts.csswg.org/css-borders-4/#propdef-border-width) values: [2px], [4px],
and [3px].

Because [private
properties](#private-property) generally can't be [registered custom
properties](https://drafts.css-houdini.org/css-properties-values-api-1/#registered-custom-property), if you *did* want the preceding example to resolve the
[em](https://drafts.csswg.org/css-values-4/#em) length against the
[`section`](https://html.spec.whatwg.org/multipage/sections.html#the-section-element) element, you can't get that behavior by default.

This can be resolved with a [custom
function](#custom-function),
and might be addressed more directly in CSS in the future:

```
@function --as-length(--x <length>) { result: var(--x); }
section {
 font-size: 10px;
 @private { --size: --as-length(.2em); }
 &, & > *, & > * > * {
 border-width: var(--size);
 }
}
section > h1 {
 font-size: 20px;
}
section > h1 > small {
 font-size: 15px;
}
```

Here, because the [custom
function](#custom-function)
argument has type
[\<length\>](https://drafts.csswg.org/css-values-4/#length-value), it computes the [.2em] value
against the element's
[font-size](https://drafts.csswg.org/css-fonts-4/#propdef-font-size), returning [2px]. This then
inherits as the
[px](https://drafts.csswg.org/css-values-4/#px) value to its descendants, and is unaffected by
changes in [font-size].

Many of the example above work
identically with [mixins](#mixin),
since [mixin parameters](#mixin-args) define [private
properties](#private-property). Notably, whether a [mixin
parameter] is typed or untyped can change its
visible behavior in the same ways as the previous examples illustrated.
Given the following two nearly-identical [mixins]:

```
@mixin --untyped(--size) {
 &, & > *, & > * > * {
 border-width: var(--size);
 }
}
@mixin --typed(--size <length>) {
 &, & > *, & > * > * {
 border-width: var(--size);
 }
}
```

Then, in the following examples we get various behaviors:

```
section {
 @apply --untyped(2px);
}
section > h1 {
 --size: 4px;
}
section > h1 > small {
 --size: 3px;
}
```

In this example, the [\--size] [custom
properties](https://drafts.csswg.org/css-variables-2/#custom-property) are distinct from the [\--size] [private
property](#private-property) defined by the [mixin
parameter](#mixin-args), so all
three elements share a [2px]
[border-width](https://drafts.csswg.org/css-borders-4/#propdef-border-width).

```
section {
 font-size: 10px;
 @apply --untyped(.2em);
}
section > h1 {
 font-size: 20px;
}
section > h1 > small {
 font-size: 15px;
}
```

In this example, the [.2em] is left unresolved in the [mixin
parameter](#mixin-args), so every
element gets its own [border-width:
.2em](https://drafts.csswg.org/css-borders-4/#propdef-border-width) value, resolving to three different lengths
based on each element's
[font-size](https://drafts.csswg.org/css-fonts-4/#propdef-font-size).

```
section {
 font-size: 10px;
 @apply --typed(.2em);
}
section > h1 {
 font-size: 20px;
}
section > h1 > small {
 font-size: 15px;
}
```

In this example, because the [mixin
parameter](#mixin-args) is typed
as
[\<length\>](https://drafts.csswg.org/css-values-4/#length-value), it resolves the [.2em] to
[2px] on the applying element, and all three elements share a
[2px]
[border-width](https://drafts.csswg.org/css-borders-4/#propdef-border-width).

### 6.1. Registering Private Properties

Just like normal [custom
properties](https://drafts.csswg.org/css-variables-2/#custom-property), [private
properties](#private-property) are, by default, unregistered: they accept any syntax,
do not interpret their values in any way, automatically inherit, etc.

Also like normal [custom
properties](https://drafts.csswg.org/css-variables-2/#custom-property), [private
properties](#private-property) can become [registered custom
properties](https://drafts.css-houdini.org/css-properties-values-api-1/#registered-custom-property) via the
[\@property](https://drafts.css-houdini.org/css-properties-values-api-1/#at-ruledef-property) rule. While global property registrations do not
apply to [private properties], a
[\@property] rule inside of a
[\@private](#private) rule
*does*.

A
[\@property](https://drafts.css-houdini.org/css-properties-values-api-1/#at-ruledef-property) rule inside of a
[\@private](#private) rule
defines a [private property
name](#private-property-names) for the parent [style
rule](https://drafts.csswg.org/css-syntax-3/#style-rule), just like using the [private
property](#private-property) normally does. Its [custom property
registration](https://drafts.css-houdini.org/css-properties-values-api-1/#custom-property-registration) only applies to that [private
property], not any other of the same name.

For example, in the following
[mixin](#mixin), both [\--one]
and [\--two] are registered as
[\<color\>](https://drafts.csswg.org/css-color-5/#typedef-color) properties, one as an argument and
one explicitly with a
[\@property](https://drafts.css-houdini.org/css-properties-values-api-1/#at-ruledef-property) rule:

```
@mixin --colors(--one <color>) {
 @private {
 @property --two <color>: blue;
 /* Using the shorthand @property form.
 "blue" is the initial value, but if
 nothing overrides it, that's basically
 identical to just setting
 --two: blue;
 */
 --three: green;
 /* not registered, so this is just a keyword */
 }
 --one: 1; /* invalid, since --one is a <color> */
 --two: 2; /* ditto for --two */
 --three: 3; /* this is valid! */
}
```

## 7. CSSOM

TODO Supply the OM for
[\@mixin](#at-ruledef-mixin)/etc.

Tests

- [at-function-cssom.html](https://wpt.fyi/results/css/css-mixins/functions/at-function-cssom.html "css/css-mixins/functions/at-function-cssom.html")
 [[(live
 test)]](http://wpt.live/css/css-mixins/functions/at-function-cssom.html)
 [[(source)]](https://github.com/web-platform-tests/wpt/blob/master/css/css-mixins/functions/at-function-cssom.html)
- [function-invalidation.html](https://wpt.fyi/results/css/css-mixins/functions/function-invalidation.html "css/css-mixins/functions/function-invalidation.html")
 [[(live
 test)]](http://wpt.live/css/css-mixins/functions/function-invalidation.html)
 [[(source)]](https://github.com/web-platform-tests/wpt/blob/master/css/css-mixins/functions/function-invalidation.html)

### 7.1. The [`CSSFunctionRule` Interface]
The [`CSSFunctionRule`](#cssfunctionrule) interface represents a
[\@function](#at-ruledef-function) rule.

```
[Exposed=Window]
interface CSSFunctionRule : CSSGroupingRule {
 readonly attribute CSSOMString name;
 sequence<FunctionParameter> getParameters();
 readonly attribute CSSOMString returnType;
};
```

[`name`], of type [CSSOMString](https://drafts.csswg.org/cssom-1/#cssomstring), readonly
: The name of the [custom
 function](#custom-function).

[`returnType`], of type [CSSOMString](https://drafts.csswg.org/cssom-1/#cssomstring), readonly
: The [return
 type](#custom-function-return-type) of the [custom
 function](#custom-function), represented as a [syntax
 string](https://drafts.css-houdini.org/css-properties-values-api-1/#syntax-strings).
 If the [custom function] has no return
 type, returns `"*"`.

```
dictionary FunctionParameter {
 required CSSOMString name;
 required CSSOMString type;
 CSSOMString defaultValue;
};
```

name
: The name of the [function
 parameter](#custom-function-function-parameter).

type
: The
 [type](#custom-function-parameter-parameter-type) of the [function
 parameter](#custom-function-function-parameter), represented as a [syntax
 string](https://drafts.css-houdini.org/css-properties-values-api-1/#syntax-strings),
 or `"*"` if the
 [parameter] has no
 type.

defaultValue
: The [default
 value](#custom-function-parameter-default-value) of the [function
 parameter](#custom-function-function-parameter), or \`null\` if the argument does not have a
 default.

While declarations may be specified directly within a
[\@function](#at-ruledef-function) rule, they are not represented as such in the CSSOM.
Instead, consecutive segments of declarations appear as if wrapped in
[`CSSFunctionDeclarations`](#cssfunctiondeclarations) rules.

 This also applies to the \"leading\" declarations in
the [\@function](#at-ruledef-function) rule, i.e those that do not follow another
nested rule.

```
@function --bar() {
 --x: 42;
 result: var(--y);
 @media (width > 1000px) {
 /* ... */
 }
 --y: var(--x);
}
```

The above will appear in the CSSOM as:

```
@function --bar() {
 /* CSSFunctionDeclarations { */
 --x: 42;
 result: var(--y);
 /* } */
 @media (width > 1000px) {
 /* ... */
 }
 /* CSSFunctionDeclarations { */
 --y: var(--x);
 /* } */
}
```

To [serialize a CSSFunctionRule], return the concatenation of the
following:

1. The string `"@function"` followed by
 a single SPACE (U+0020).

2. The result of performing [serialize an
 identifier](https://drafts.csswg.org/cssom-1/#serialize-an-identifier) on the name of the [custom
 function](#custom-function), followed by a single LEFT PARENTHESIS (U+0028).

3. The result of [serialize a function
 parameter](#serialize-a-function-parameter) on each of the [custom
 function's](#custom-function)
 [parameters](#custom-function-function-parameter), all joined by `", "` (COMMA U+002C, followed by a single SPACE
 U+0020).

4. A single RIGHT PARENTHESIS (U+0029).

5. If the [custom
 function](#custom-function) has [return
 type](#custom-function-return-type), and that [return
 type] is not the [universal
 syntax
 definition](https://drafts.css-houdini.org/css-properties-values-api-1/#universal-syntax-definition) (\"\*\"):

 - A single SPACE (U+0020), followed by the string
 `"returns"`, followed by a single
 SPACE (U+0020).

 - The result of performing [serialize a CSS
 type](#serialize-a-css-type) on that
 [type](#custom-function-return-type).

6. A single SPACE (U+0020), followed by a LEFT CURLY BRACKET (U+007B).

7. The result of performing [serialize a CSS
 rule](https://drafts.csswg.org/cssom-1/#serialize-a-css-rule) on each rule in cssRules, filtering out empty
 strings, each preceded by a single SPACE (U+0020).

 [Serialize a CSS
 rule](https://drafts.csswg.org/cssom-1/#serialize-a-css-rule) can return an empty string when serializing an
 empty [`CSSFunctionDeclarations`](#cssfunctiondeclarations) rule.

8. A single SPACE (U+0020), followed by a single RIGHT CURLY BRACKET
 (U+007D).

To [serialize a function parameter], return the concatenation of the
following:

1. The result of performing [serialize an
 identifier](https://drafts.csswg.org/cssom-1/#serialize-an-identifier) on the name of the [function
 parameter](#custom-function-function-parameter).

2. If the [function
 parameter](#custom-function-function-parameter) has a
 [type](#custom-function-parameter-parameter-type), and that
 [type] is not
 the [universal syntax
 definition](https://drafts.css-houdini.org/css-properties-values-api-1/#universal-syntax-definition):

 - A single SPACE (U+0020), followed by the result of performing
 [serialize a CSS
 type](#serialize-a-css-type) on that
 [type](#custom-function-parameter-parameter-type).

3. If the [function
 parameter](#custom-function-function-parameter) has a [default
 value](#custom-function-parameter-default-value):

 - A single COLON (U+003A), followed by a single SPACE (U+0020),
 followed by the result of performing [serialize a CSS
 value](https://drafts.csswg.org/cssom-1/#serialize-a-css-value) on that value.

To [serialize a CSS type], return the concatenation of the following:

1. If the [\<css-type\>](#typedef-css-type) consists of a single
 [\<syntax-component\>](https://drafts.csswg.org/css-values-5/#typedef-syntax-component), return the corresponding [syntax
 string](https://drafts.css-houdini.org/css-properties-values-api-1/#syntax-strings).

2. Otherwise, return the concatenation of the following:

 - The string `"type("`, i.e.
 `"type"` followed by a single LEFT
 PARENTHESIS (U+0028).

 - The corresponding [syntax
 string](https://drafts.css-houdini.org/css-properties-values-api-1/#syntax-strings).

 - The string `")"`, i.e. a single
 RIGHT PARENTHESIS (U+0029).

### 7.2. The [`CSSFunctionDeclarations` Interface]
The [`CSSFunctionDeclarations`](#cssfunctiondeclarations) interface represents a run of consecutive
[declarations](https://drafts.csswg.org/css-syntax-3/#declaration) within a
[\@function](#at-ruledef-function) rule.

```
[Exposed=Window]
interface CSSFunctionDescriptors : CSSStyleDeclaration {
 attribute [LegacyNullToEmptyString] CSSOMString result;
};

[Exposed=Window]
interface CSSFunctionDeclarations : CSSRule {
 [SameObject, PutForwards=cssText] readonly attribute CSSFunctionDescriptors style;
};
```

The [`style`] attribute must return a
[`CSSFunctionDescriptors`](#cssfunctiondescriptors) object for the rule, with the following properties:

[computed flag](https://drafts.csswg.org/cssom-1/#cssstyledeclaration-computed-flag)

: Unset

[readonly flag](https://drafts.csswg.org/cssom-1/#cssstyledeclaration-readonly-flag)

: Unset

[declarations](https://drafts.csswg.org/cssom-1/#cssstyledeclaration-declarations)

: The declared declarations in the rule, in [specified
 order](https://drafts.csswg.org/cssom-1/#concept-declarations-specified-order). [This includes any [local
 variables](#local-variables).]

[parent CSS rule](https://drafts.csswg.org/cssom-1/#cssstyledeclaration-parent-css-rule)

: [this](https://webidl.spec.whatwg.org/#this)

[owner node](https://drafts.csswg.org/cssom-1/#cssstyledeclaration-owner-node)

: Null

The [`CSSFunctionDeclarations`](#cssfunctiondeclarations) rule, like [`CSSNestedDeclarations`](https://drafts.csswg.org/css-nesting-1/#cssnesteddeclarations),
[serializes](https://drafts.csswg.org/cssom-1/#serialize-a-css-rule) as if its [declaration
block](https://drafts.csswg.org/cssom-1/#css-declaration-block) had been
[serialized](https://drafts.csswg.org/cssom-1/#serialize-a-css-declaration-block) directly.

### 7.3. The [`CSSMixinRule` Interface]
The [`CSSMixinRule`](#cssmixinrule) interface represents a
[\@mixin](#at-ruledef-mixin) rule.

```
[Exposed=Window]
interface CSSMixinRule : CSSGroupingRule {
 readonly attribute CSSOMString name;
 sequence<FunctionParameter> getParameters();
 readonly attribute boolean contents;
};
```

[`name`], of type [CSSOMString](https://drafts.csswg.org/cssom-1/#cssomstring), readonly
: The result of [serialize an
 identifier](https://drafts.csswg.org/cssom-1/#serialize-an-identifier) on the [mixin](#mixin)'s name.

[`getParameters()`]
: Returns [function
 parameters](#custom-function-function-parameter) associated with the
 [mixin](#mixin), excluding any
 \'@contents\' parameter.

[`contents`], of type [boolean](https://webidl.spec.whatwg.org/#idl-boolean), readonly
: True if the [mixin](#mixin)
 accepts a [contents block](#contents-block), and false otherwise.

While declarations may be specified directly within a
[\@mixin](#at-ruledef-mixin) rule, they are not represented as such in the CSSOM.
Instead, consecutive segments of declarations appear as if wrapped in
[`CSSNestedDeclarations`](https://drafts.csswg.org/css-nesting-1/#cssnesteddeclarations) rules.

This is similar to [how segments of bare declarations within
\'@function\' are wrapped](#function-declarations-example), except with
[`CSSNestedDeclarations`](https://drafts.csswg.org/css-nesting-1/#cssnesteddeclarations) as the wrapper rather than
[`CSSFunctionDeclarations`](#cssfunctiondeclarations).

To [serialize a CSSMixinRule], return the concatenation of the
following:

1. The string `"@mixin"` followed by a
 single SPACE (U+0020).

2. The result of performing [serialize an
 identifier](https://drafts.csswg.org/cssom-1/#serialize-an-identifier) on the name of the [mixin](#mixin).

3. If the [mixin](#mixin) has at
 least one
 [parameter](#custom-function-function-parameter):

 1. A single LEFT PARENTHESIS (U+0028).

 2. The result of [serialize a function
 parameter](#serialize-a-function-parameter) on each of the
 [mixin's](#mixin)
 [parameters](#custom-function-function-parameter), all joined by `", "` (COMMA U+002C, followed by a single SPACE
 U+0020).

 3. A single RIGHT PARENTHESIS (U+0029).

4. A single LEFT CURLY BRACKET (U+007B), followed by a SPACE (U+0020).

5. The result of performing [serialize a CSS
 rule](https://drafts.csswg.org/cssom-1/#serialize-a-css-rule) on each rule in cssRules, filtering out empty
 strings, all joined by a single SPACE (U+0020).

6. A single SPACE (U+0020), followed by a single RIGHT CURLY BRACKET
 (U+007D).

### 7.4. The [`CSSApplyBlockRule` Interface]
The [`CSSApplyBlockRule`](#cssapplyblockrule) interface represents an
[\@apply](#at-ruledef-apply) rule with a [contents
block](#contents-block).

```
[Exposed=Window]
interface CSSApplyBlockRule : CSSGroupingRule {
 readonly attribute CSSOMString name;
 sequence<CSSOMString> getArguments();
};
```

[`name`], of type [CSSOMString](https://drafts.csswg.org/cssom-1/#cssomstring), readonly
: If the [\@apply](#at-ruledef-apply) rule has an associated
 [\<dashed-ident\>](https://drafts.csswg.org/css-values-4/#typedef-dashed-ident), the result of [serialize an
 identifier](https://drafts.csswg.org/cssom-1/#serialize-an-identifier) on that
 [ident](https://drafts.csswg.org/css-values-4/#css-css-identifier). Otherwise, the result of [serialize an
 identifier] on the name of the
 associated
 [\<dashed-function\>](#typedef-dashed-function).

[`getArguments()`]
: Returns a sequence of arguments as strings, each item
 [serialized](https://drafts.csswg.org/css-variables-1/#serializing-custom-props)
 as if it had been the specified value of a [custom
 property](https://drafts.csswg.org/css-variables-2/#custom-property).

The [child CSS
rules](https://drafts.csswg.org/cssom-1/#concept-css-rule-child-css-rules) of a [`CSSApplyBlockRule`](#cssapplyblockrule) represent the [contents
block](#contents-block) of
the [\@apply](#at-ruledef-apply) rule.

As for [`CSSMixinRule`](#cssmixinrule), consecutive segments of declarations specified
directly within the [contents
block](#contents-block) of an
[\@apply](#at-ruledef-apply) rule are represented as [`CSSNestedDeclarations`](https://drafts.csswg.org/css-nesting-1/#cssnesteddeclarations).

To [serialize a CSSApplyBlockRule], return the concatenation of the
following:

1. The string `"@apply"` followed by a
 single SPACE (U+0020).

2. The result of performing [serialize an \@apply
 prelude](#serialize-an-apply-prelude) on the
 [\@apply](#at-ruledef-apply) rule.

3. A single SPACE (U+0020).

4. A single LEFT CURLY BRACKET (U+007B), followed by a SPACE (U+0020).

5. The result of performing [serialize a CSS
 rule](https://drafts.csswg.org/cssom-1/#serialize-a-css-rule) on each rule in cssRules, filtering out empty
 strings, all joined by a single SPACE (U+0020).

6. A single SPACE (U+0020), followed by a RIGHT CURLY BRACKET (U+007D).

To [serialize an \@apply prelude], given an
[\@apply](#at-ruledef-apply) rule, return the concatenation of the following:

1. The [`name`](#dom-cssapplyblockrule-name) of the
 [\@apply](#at-ruledef-apply) rule.

2. If the [\@apply](#at-ruledef-apply) rule has at least one argument, the concatenation
 of:

 - A single LEFT PARENTHESIS (U+0028).

 - The result of performing [serialize a function
 argument](#serialize-a-function-argument) on each argument, all joined by `", "`.

 - A single RIGHT PARENTHESIS (U+0029).

To [serialize a function argument], given a
[\<declaration-value\>](https://drafts.csswg.org/css-syntax-3/#typedef-declaration-value) `argument`:

1. [Serialize](https://drafts.csswg.org/css-variables-1/#serializing-custom-props)
 `argument` as if it had been the specified value of a
 [custom
 property](https://drafts.csswg.org/css-variables-2/#custom-property), and let `serialized argument` be the
 result.

 :::
 This means that an argument serializes exactly as written, except
 with leading and trailing whitespace removed.
 :::

2. If `serialized argument` does not contain any top-level
 [\<comma-token\>](https://drafts.csswg.org/css-syntax-3/#typedef-comma-token)s, nor any top-level
 [\<{-token\>](https://drafts.csswg.org/css-syntax-3/#tokendef-open-curly)s, return
 `serialized argument`.

3. Otherwise, return the concatenation of the following:

 - A single LEFT CURLY BRACKET (U+007B), followed by a SPACE
 (U+0020).

 - The value of `serialized argument`.

 - A single SPACE (U+0020), followed by a RIGHT CURLY BRACKET
 (U+007D).

 :::
 See [CSS Values 5 § 3.1.1 Commas in Function
 Arguments](https://drafts.csswg.org/css-values-5/#component-function-commas)
 for more information on [free-form
 productions](https://drafts.csswg.org/css-values-5/#free-form-productions).
 :::

### 7.5. The [`CSSApplyStatementRule` Interface]
The [`CSSApplyStatementRule`](#cssapplystatementrule) interface represents an
[\@apply](#at-ruledef-apply) rule without a [contents
block](#contents-block).

```
[Exposed=Window]
interface CSSApplyStatementRule : CSSRule {
 readonly attribute CSSOMString name;
 sequence<CSSOMString> getArguments();
};
```

[`name`], of type [CSSOMString](https://drafts.csswg.org/cssom-1/#cssomstring), readonly
: The same as [`CSSApplyBlockRule.name`](#dom-cssapplyblockrule-name).

[`getArguments()`]
: The same as [`CSSApplyBlockRule.getArguments()`](#dom-cssapplyblockrule-getarguments).

To [serialize a
CSSApplyStatementRule], return the concatenation of the
following:

1. The string `"@apply"` followed by a
 single SPACE (U+0020).

2. The result of performing [serialize an \@apply
 prelude](#serialize-an-apply-prelude) on the
 [\@apply](#at-ruledef-apply) rule.

3. A single SEMICOLON (U+003B).

### 7.6. The [`CSSContentsBlockRule` Interface]
The [`CSSContentsBlockRule`](#csscontentsblockrule) interface represents a
[\@contents](#at-ruledef-contents) rule with a [fallback
block](#fallback-block).

```
[Exposed=Window]
interface CSSContentsBlockRule : CSSGroupingRule ;
```

The [child CSS
rules](https://drafts.csswg.org/cssom-1/#concept-css-rule-child-css-rules) of a [`CSSContentsBlockRule`](#csscontentsblockrule) represent the [fallback
block](#fallback-block) of the
[\@contents](#at-ruledef-contents) rule.

As for [`CSSMixinRule`](#cssmixinrule) and [`CSSApplyBlockRule`](#cssapplyblockrule), consecutive segments of declarations specified
directly within the [fallback
block](#fallback-block) of a
[\@contents](#at-ruledef-contents) rule are represented as [`CSSNestedDeclarations`](https://drafts.csswg.org/css-nesting-1/#cssnesteddeclarations).

To [serialize a CSSContentsBlockRule], return the concatenation of
the following:

1. The string `"@contents"` followed by
 a single SPACE (U+0020).

2. A single LEFT CURLY BRACKET (U+007B), followed by a SPACE (U+0020).

3. The result of performing [serialize a CSS
 rule](https://drafts.csswg.org/cssom-1/#serialize-a-css-rule) on each rule in cssRules, filtering out empty
 strings, all joined by a single SPACE (U+0020).

4. A single SPACE (U+0020), followed by a RIGHT CURLY BRACKET (U+007D).

### 7.7. The [`CSSContentsStatementRule` Interface]
The [`CSSContentsStatementRule`](#csscontentsstatementrule) interface represents a
[\@contents](#at-ruledef-contents) rule without a [fallback
block](#fallback-block).

```
[Exposed=Window]
interface CSSContentsStatementRule : CSSRule ;
```

To [serialize a
CSSContentsStatementRule], return the string
`"@contents"`, followed by a single
SEMICOLON (U+003B).

## 8. Privacy Considerations

The constructs defined by this specification are defined and used
entirely within CSS; they expose no new information.

## 9. Security Considerations

No issues have been opened against this specification.

## 10. Changes

Changes since the [First Public Working Draft of 15 May
2025](https://www.w3.org/TR/2025/WD-css-mixins-1-20250515/):

- Made parentheses optional for mixins without parameters. Mixins with
 no parameters serialize without parentheses. ([Issue
 13015](https://github.com/w3c/csswg-drafts/issues/13015))

- Made
 [\@layer](https://drafts.csswg.org/css-cascade-5/#at-ruledef-layer) invalid within a [mixin
 body](#mixin-body). ([Issue
 12417](https://github.com/w3c/csswg-drafts/issues/12417))

- Added Web Platform Tests coverage
