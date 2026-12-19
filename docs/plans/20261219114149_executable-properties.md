# Executable properties for StyleCapsule

The [implementation record](../issues/20261219114421_executable-properties-pressure.md) links the results. Follow the [replay instructions](../../spec/README.md#executable-properties) to check a change. A few laws over public results can cover combinations that individual examples miss. Keep each law with the RSpec examples that exercise it. Existing [signatures](../../sig/style_capsule.rbs) describe argument and result types. The [counterexamples and replay commands](../issues/20261219114148_scoping-and-cache-counterexamples.md) show where values or sequences matter.

## Participants

Andrei Makarov (@amkisko)

## 1. Scope each selector independently

Let P_c be selector patching with a fixed valid capsule id c. Start with one flat rule, a fixed declaration, and a top-level selector list. Each branch is a class selector, a quoted attribute selector, or one of these already prefixed for c. Use a fixture with matching elements inside and outside one wrapper. Exclude host selectors, combinators across the wrapper, foreign capsule ids and nested capsules from this first law.

For each branch s and DOM D, let M(s,D) be its matching elements and W(c,D) the strict descendants of the wrapper. Require both inclusion directions in

```text
M(P_c(s), D) = M(s, D) intersect W(c, D)
P_c([s, t])  = [P_c(s), P_c(t)]
```

The second equality compares ordered selector branches with the declaration unchanged. A comma in a string or function belongs to the branch. Construct inputs from known branches so the test never needs the production splitter. Compare with independently prefixed branches. An empty stylesheet would pass containment alone.

- First reproduce the mixed list and the rule after a layer statement in [CssProcessor specs](../../spec/style_capsule/css_processor_spec.rb). Require the inner match and exclude the outer sibling. Use the existing Ruby and RSpec stack with a finite product of branches.
- Give strings their own check. Preserve the value of a quoted declaration containing comment delimiters. Exercise escaped quotes and brackets before extending the grammar.
- Replay the browser fixture after each fix. Compare computed style against hand-scoped CSS, including a competing rule for `:is()`. A matching set alone cannot establish precedence. Keep browser tooling optional for the pilot.
- Keep `P_c(P_c(x)) = P_c(x)` as a secondary check only where both inputs fit the byte limit. It held even for broken results. Do not apply it to nesting, which adds a wrapper. Check the RFC 0003 byte boundary separately for both strategies, including blank and multibyte input.

## 2. Specify when cached CSS may be reused

For a fixed component, capsule, namespace and strategy, let H(history, x) be the CSS emitted for render x after draining earlier head output. Let k(x) be the key returned by a deterministic Proc. If that key controls reuse, require

```text
k(a) != k(b)  implies  H([a], b) = H([], b)
```

The Proc key partitions the component cache. A false admission decision bypasses reads and writes. The stored deadline bounds reuse even if the next callback returns a later one. For a time entry written at t with a positive TTL d and no eviction, reuse is allowed exactly while now < t + d.

Test red then blue against a cold blue render through Phlex and ViewComponent. Include a same-key hit, a refused write and an expired entry. Compare head output. Keep the [registry cache](../../lib/style_capsule/stylesheet_registry.rb#L340) distinct from the per-class cache of scoped CSS.

## 3. Model registry transitions

For each named namespace n, use maps E and R of eager and request file options by path, plus an ordered list I of request inline CSS. With no registrations during rendering, [RFC 0005](../../rfcs/0005-stylesheet-registry.md) gives the following model for a successful head render.

```text
files(n) = E[n].merge(R[n])    # request options win
render(n) emits files(n) followed by I[n]
after render(n): R[n] = {}, I[n] = [], E unchanged
for m != n: state_after[m] = state_before[m]
```

Compare emitted tags and pending state after short sequences of register, register_eager, register_inline, render and clear. Reuse a path in two namespaces. Start with explicit namespaces because nil has operation-specific meaning. Repeated renders may emit eager files again. A head render consumes the registrations it started with. Replacements and identical new arrivals during callbacks remain pending. A failed render keeps the batch.

## Evaluation

For each change, show a failing example on the original code, fix one cause, replay the minimized case and the finite set, then run the [focused and full checks](../../spec/README.md). Record distinct confirmed defects, rejected assumptions, replay time and any cases that fail to reproduce. Expand only if the generated combinations add reproducible coverage beyond the named examples at acceptable suite cost. Keep ordinary integration tests for framework wiring and initialization. No new dependency or general proof system is proposed.

## Research and limits

- [Claessen and Hughes, QuickCheck](https://www.cs.tufts.edu/~nr/cs257/archive/john-hughes/quick.pdf) describe executable properties and why input distribution matters. Here a small, enumerable grammar makes the cases explicit.
- [Ravi and Coblenz, An Empirical Evaluation of Property-Based Testing in Python](https://cseweb.ucsd.edu/~mcoblenz/assets/pdf/OOPSLA_2025_PBT.pdf) found higher average mutation detection per property test in their sample. The observational comparison cannot establish causation or predict a gain for this Ruby library.
- [Hypothesis stateful testing](https://hypothesis.readthedocs.io/en/latest/stateful.html) illustrates checking operation sequences against a simpler model. The registry proposal borrows the technique. Its value here remains unmeasured.
