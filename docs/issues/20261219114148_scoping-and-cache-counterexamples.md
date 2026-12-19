# CSS scoping and inline cache counterexamples

## Participants

Andrei Makarov (@amkisko)

## Decisions

This record describes the initial read-only review. See the [implementation and pressure results](20261219114421_executable-properties-pressure.md) for the later fixes. These are targeted probes of public behavior at `0afdab0` on Ruby 4.0.2. The browser comparison uses hand-scoped rules as the reference. The proposed branch rule interprets RFC 0003's exemption for existing scopes per selector. Applying it to a whole list leaves unrelated selectors global.

## Effects

Observed findings, high confidence in the outputs. Severity reflects the demonstrated effect. The inputs were deliberately chosen to distinguish implementations. Counts describe only these fixtures.

1. High, selector isolation. In [patch_selectors](https://github.com/amkisko/style_capsule.rb/blob/0afdab09214e0d10429c1386545e4f9cad43fc1c/lib/style_capsule/css_processor.rb#L210), a capsule marker skips the whole list. In the 16 ordered pairs below, the 8 mixed pairs differed from separate processing. In Chrome, `[data-capsule="x"] .a, .b` styled a matching sibling outside the wrapper. So did `@layer base; .b` because scanning continued past the statement. Handle top-level statement boundaries and check each top-level branch separately.
2. Medium, match and cascade preservation. The [comma split](https://github.com/amkisko/style_capsule.rb/blob/0afdab09214e0d10429c1386545e4f9cad43fc1c/lib/style_capsule/css_processor.rb#L254) broke `[title="a,b"]` and inserted a second attribute inside `:is()`. Chrome lost the intended match in the first case. In the second, a later equally specific rule lost on `.b`. The [comment remover](https://github.com/amkisko/style_capsule.rb/blob/0afdab09214e0d10429c1386545e4f9cad43fc1c/lib/style_capsule/css_processor.rb#L134) also turned the literal `"a/*b*/c"` into `"ac"`. Respect quoted strings, escapes, comments, brackets and parentheses when finding boundaries. The [string spec](https://github.com/amkisko/style_capsule.rb/blob/0afdab09214e0d10429c1386545e4f9cad43fc1c/spec/style_capsule/css_processor_spec.rb#L198) uses plain text inside the quotes.
3. Medium, stale Phlex head CSS. With a Proc returning distinct keys, then separately with a Proc declining the first write, red followed by blue emitted red twice. Clearing the inline cache restored blue. The uncached control emitted red then blue. [Component](https://github.com/amkisko/style_capsule.rb/blob/0afdab09214e0d10429c1386545e4f9cad43fc1c/lib/style_capsule/component.rb#L178) supplies a class and capsule key. The [registry](https://github.com/amkisko/style_capsule.rb/blob/0afdab09214e0d10429c1386545e4f9cad43fc1c/lib/style_capsule/stylesheet_registry.rb#L376) ignores the Proc key on read and both key and admission on write. [RFC 0006](../../rfcs/0006-cache-and-file-writer.md) and the [README](../../README.md#custom-proc-caching) suggest caller control. A [ViewComponent spec](https://github.com/amkisko/style_capsule.rb/blob/0afdab09214e0d10429c1386545e4f9cad43fc1c/spec/integration/view_component_integration_spec.rb#L355) explicitly assumes the generated key. Resolve that conflict before changing reuse. Check ViewComponent separately.
4. Medium, standalone initialization. In this bundle, [current_time](https://github.com/amkisko/style_capsule.rb/blob/0afdab09214e0d10429c1386545e4f9cad43fc1c/lib/style_capsule/stylesheet_registry.rb#L108) raised `NameError` for `ActiveSupport::IsolatedExecutionState` during the first cached render without preloading ActiveSupport. The two commands below isolate the difference. Verify optional initialization in a fresh process before choosing a clock fallback. No upstream defect established.
5. Low, size limit. Both [processor entry points](https://github.com/amkisko/style_capsule.rb/blob/0afdab09214e0d10429c1386545e4f9cad43fc1c/lib/style_capsule/css_processor.rb#L51) returned 1,000,001 spaces unchanged and rejected the same byte count of letters. Check size before the whitespace shortcut while preserving nil and in-limit blank input.

## Source

[Attribute scoping](../../rfcs/0003-attribute-scoping.md) and [component integrations](../../rfcs/0004-component-integrations.md) define the local contract. The CSS references are [string tokens](https://www.w3.org/TR/css-syntax-3/#consume-string-token), [specificity](https://www.w3.org/TR/selectors-4/#specificity-rules) and [layer statements](https://www.w3.org/TR/css-cascade-5/#layer-decl).

### Baseline and clock

The focused suite passed 113 examples. Adding integration coverage passed 136. The standalone clock commands returned `NameError` and `Time`, respectively.

```sh
bundle exec rspec spec/style_capsule/css_processor_spec.rb spec/style_capsule/stylesheet_registry_spec.rb
bundle exec rspec spec/style_capsule/css_processor_spec.rb spec/style_capsule/stylesheet_registry_spec.rb spec/integration/phlex_integration_spec.rb spec/integration/view_component_integration_spec.rb --format progress
bundle exec ruby -Ilib -rstyle_capsule -e 'p StyleCapsule::StylesheetRegistry.current_time.class'
bundle exec ruby -Ilib -ractive_support -rstyle_capsule -e 'p StyleCapsule::StylesheetRegistry.current_time.class'
```

### Ruby reproducer

Run from the checkout. The pair comparison fixes the whitespace and declaration for this small grammar. The browser probe below checks whether the difference matters.

```sh
bundle exec ruby -Ilib -ractive_support -rstyle_capsule -rphlex <<'RUBY'
processor = StyleCapsule::CssProcessor
prefix = '[data-capsule="x"] '
branches = [".a", ".b", prefix + ".a", prefix + ".b"]
pairs = branches.product(branches)
failures = pairs.reject do |pair|
  rule = " { color: red }"
  combined = processor.scope_selectors(pair.join(", ") + rule, "x")
  separate = pair.map { |s| processor.scope_selectors(s + rule, "x").delete_suffix(rule) }
  combined == separate.join(", ") + rule
end
p [pairs.size, failures.size, failures.first]
p processor.scope_selectors('.a::before { content: "a/*b*/c" }', "x")
[:scope_selectors, :scope_with_nesting].product([" ", "a"]).each do |method, char|
  css = char * (processor::MAX_CSS_SIZE + 1)
  p [method, char, processor.public_send(method, css, "x").bytesize]
rescue ArgumentError => error
  p [method, char, error.message]
end

class Badge < Phlex::HTML
  include StyleCapsule::Component
  capsule_id "x"
  def initialize(color) = @color = color
  def component_styles = ".badge { color: #{@color} }"
  def view_template = span(class: "badge") { "Test" }
end

registry = StyleCapsule::StylesheetRegistry
[:none, ->(css, id, ns) { [css, true, nil] }, ->(css, id, ns) { ["badge", !css.include?("red"), nil] }].each do |strategy|
  Badge.style_capsule cache_strategy: strategy, head_rendering: true
  registry.clear_inline_cache
  %w[red blue].each do |color|
    Badge.new(color).call
    p [color, registry.render_head_stylesheets]
  end
  registry.clear_inline_cache
  Badge.new("blue").call
  p ["blue after clearing", registry.render_head_stylesheets]
end
RUBY
```

### Browser reproducer

The [executable browser check](../../usr/scripts/check_scoping.rb) now covers the original five inputs plus more pairs. The original Chrome for Testing 159.0.8154.6 run found a difference in every case except the ordinary list. All five outputs survived a second patch unchanged. See [replay instructions](../../spec/README.md#executable-properties).
