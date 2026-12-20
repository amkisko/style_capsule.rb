# Running Tests

## Using polyrun

Run the full suite with polyrun so workers, coverage, and JUnit merge stay on the same contract as CI.

```bash
# Run all tests
bundle exec polyrun parallel-rspec --workers 5 --merge-failures

# Run with fail-fast (stop on first failure)
bundle exec rspec --fail-fast

# For verbose output
DEBUG=1 bundle exec rspec

# Run single spec file at exact line number
DEBUG=1 bundle exec rspec spec/style_capsule/css_processor_spec.rb:10

# Run with verbose logging
DEBUG=1 DEVLOG_ENABLED=1 DEVLOG=1 LOGLOC=1 bundle exec rspec
```

A focused file or line stays on `bundle exec rspec`. Set `POLYRUN_COVERAGE=1` for line coverage and `POLYRUN_COVERAGE_BRANCHES=1` to include branches as in CI. Inspect branch counts in `coverage/merged.json`. The Cobertura export reports line coverage only.

## Executable properties

The [property definitions](../docs/plans/20261219114149_executable-properties.md) describe the input domains and exceptions. These specs run in the normal suite. Extend the branch set, cache history or registry actions with the smallest failing case. Keep the expected value independent of the production parser and cache.

```bash
bundle exec rspec spec/style_capsule/{scoping_properties,inline_cache_properties,registry_transitions}_spec.rb spec/integration --format progress
```

### Generated cases and invariants

`make test` includes `make properties`. CI runs the same Polyrun checks in the quality job. Running RSpec alone covers the exhaustive short cases. The separate `properties` suite uses seed 42 and 100 generated cases per check.

- `selector_lists` combines existing scopes, quoted and escaped commas, nested selectors and multibyte names. It checks the complete stylesheet around keyframes and repeats the rewrite to check idempotence. An explicit example exercises the 100-character capsule ID limit.
- `registry` compares 25 operations per case with an ordered set of paths per namespace. Each transition checks file order and pending state. Rendering must return the predicted links and consume only that namespace. Rejected paths must leave the observed state unchanged.

Use the failure report's ID, seed and zero-based index to replay a case. Use `--example-index` for an explicit example. Keep the original step count for a state machine. Run shrinking on the selector property alone.

```bash
make properties
bundle exec polyrun --suite properties property run --id selector_lists --seed 91 --cases 500 --shrink
bundle exec polyrun --suite properties property replay --id selector_lists --seed 42 --example-index 0
bundle exec polyrun --suite properties property replay --id registry --seed 42 --index 0 --steps 25
```

### Mutation checks

Run `make mutate` to reproduce the CI quality job's mutation checks. Polyrun runs a clean baseline and changes one operator at a time in isolated copies. The subjects in `polyrun.yml` limit the checks to CSS scanning and scoping against `selector_lists`, and inline cache deadlines and invalidation against the focused RSpec file.

Inspect `tmp/mutation-properties.json` and `tmp/mutation-cache.json` for each replacement and result. For a surviving mutation, check whether it changes public behavior and add a failing example if it does. Resolve incomplete runs before interpreting the results.

### Browser comparison

For the optional browser comparison, set `BROWSER` to a headless Chromium executable (default `chromium`). Run `bundle exec ruby usr/scripts/check_scoping.rb` from the checkout. The command compares computed outlines against hand-scoped rules on one local page. It fails on a missing report or any mismatch.

### Local pressure checks

Run with the project's Ruby and ActiveSupport available. On macOS use plain `ruby` so the bundled Fiddle library is available outside the application bundle. Linux reads peak RSS from procfs. This benchmark uses local data only.

```bash
ruby benchmarks/pressure.rb --self-test
ruby benchmarks/pressure.rb --measure 48
SAMPLES=7 ruby benchmarks/pressure.rb --gate 192 benchmarks/pressure_limits.json
```

The reference limits are specific to the [recorded machine and workload](../docs/issues/20261219114421_executable-properties-pressure.md). For another machine, calibrate first. From the baseline checkout run `SAMPLES=7 ruby benchmarks/pressure.rb --propose 192 > tmp/candidate.json`. Review the proposal and use that same file with `--gate` on the change. Never replace a baseline with the result under test. A nonzero exit indicates a failed check or an invalid run.

One load unit adds one UTF-8 rule for patching and nesting, one eight-selector ASCII rule and one inline registration. Each sample runs in a fresh process, warms each stage once and measures ten batches. Stage order reverses on alternate samples. The nearest-rank p95 is the slowest of ten stage measurements. Wall time, CPU and allocation counts cover all ten batches together. RSS is the process lifetime peak. Use an odd sample count of at least three. Proposals use each series' median times 1.15 rounded up. The gate compares medians. A hardening episode requires at least ten change and proof cycles.

### Delivery and reload checks

The [delivery audit](../docs/issues/20261219120131_delivery-and-reload-pressure.md) records the inputs, failures, iterations and raw samples. Reproduce the behavioral checks and local gate with the project Ruby and Phlex installed.

```bash
bundle exec rspec spec/style_capsule/{response_lifecycle,cache_lifecycle,class_registry,component_builder,css_file_writer,css_file_writer_fallback,standalone_helper,registry_transitions,scoping_properties}_spec.rb spec/integration --format progress
SCENARIO=delivery ruby benchmarks/pressure.rb --self-test
SCENARIO=delivery ruby benchmarks/pressure.rb --measure 48
SAMPLES=15 SCENARIO=delivery ruby benchmarks/pressure.rb --gate 192 benchmarks/delivery_candidate.json
```

Use the same sample rules as above. One unit adds one Phlex render, one eager path with one request registration, one pending path and poll, and one chunked Rack response. Odd paths use another namespace so a load of n produces n + floor(n/2) links. Calibration also checks output on two units. Timing varies with garbage collection and host load. For a new host, run the same scripts against both trees and use `SAMPLES=15 SCENARIO=delivery ruby benchmarks/pressure.rb --propose 192` on the reference tree first.

The following properties have independent checks.

- Rejoining a fixed HTML byte sequence split at any single byte must give the same injected document and byte length. Captured style extraction must match explicit CSS plus the remaining markup.
- A render resolves one style value. A cache fill started before a clear may finish the render but cannot publish to the next generation. A repeated key at capacity keeps the distinct key count unchanged.
- For nesting, every structural brace prefix has at least as many opens as closes and the final counts agree. The short-word oracle repeatedly deletes adjacent pairs. It tests both a plain sheet and one with an import.

### Response memory and lifetime

Run the [response checks](../docs/issues/20261219123306_response-lifetime-and-memory.md) from a checkout. The pressure probe uses the same sampling rules as the other scenarios. One load unit adds 4096 bytes to each response. The four stages use a single string, a split closing tag, a headless fragment and a long script. The fixture shares repeated blocks in memory. Peak RSS includes the process and fixtures.

```bash
bundle exec rspec spec/style_capsule/{stream_completion,large_response,response_lifecycle,head_injection_middleware}_spec.rb --format progress
SCENARIO=responses ruby benchmarks/pressure.rb --self-test
SCENARIO=responses ruby benchmarks/pressure.rb --measure 64
SAMPLES=9 SCENARIO=responses ruby benchmarks/pressure.rb --gate 512 benchmarks/responses_limits.json
ruby benchmarks/soak.rb 100
```

For each successful rewrite, joining all result bytes must equal inserting the style at the same byte boundary in the original document. The length must increase by exactly the inserted byte count. Stream completion must affect only the originating request.

The separate soak uses batches of 10,000 sequential requests, rotating through HTML, a sent stream, a cancelled stream, an excluded response and an application error. It checks pending state after each request, cache capacity and eager registration at checkpoints, then clearing and refilling. After two warmup batches, growth of more than one live heap slot per 100 additional requests fails the check from batch five onward. This is a local regression threshold for a fixed workload. A short run below five batches skips the growth check. Review the process peak separately for native memory.

## Test Structure

- `spec/style_capsule/` - Module and class specs for the gem's core functionality
  - `css_processor_spec.rb` - CSS selector scoping logic
  - `stylesheet_registry_spec.rb` - Thread-safe stylesheet registry
  - `component_spec.rb` - Phlex component concern
  - `helper_spec.rb` - ERB view helpers
  - `phlex_helper_spec.rb` - Phlex helper methods
  - `railtie_spec.rb` - Rails integration
  - `view_component_spec.rb` - ViewComponent component concern
  - `view_component_helper_spec.rb` - ViewComponent helper methods

- `spec/integration/` - Integration tests with real gems
  - `phlex_integration_spec.rb` - Real Phlex component integration tests (requires phlex-rails)
  - `view_component_integration_spec.rb` - Real ViewComponent integration tests (requires view_component)

Integration tests use the actual `phlex-rails` and `view_component` gems to verify real-world compatibility. These tests will be automatically skipped if the gems are not available.

### Running Integration Tests

```bash
# Run all integration tests
bundle exec rspec spec/integration/

# Run Phlex integration tests only
bundle exec rspec spec/integration/phlex_integration_spec.rb

# Run ViewComponent integration tests only
bundle exec rspec spec/integration/view_component_integration_spec.rb
```

Integration tests verify:
- Real component rendering with actual Phlex/ViewComponent gems
- CSS scoping works correctly in real components
- Head rendering functionality
- Cache strategies
- Helper methods work with real view contexts
- Scope ID generation and consistency

## RSpec Testing Guidelines

### Core Principles

- Always assume RSpec has been integrated - Never edit `rails_helper.rb` or `spec_helper.rb` or add new testing gems
- Focus on testing behavior, not implementation details
- Keep test scope minimal - start with the most crucial and essential tests
- Never test features that are built into the Rails framework
- Never write tests for performance unless specifically requested

### Test Type Selection

#### Module/Class Specs (`spec/style_capsule/`)

- Use for: Module methods, class methods, instance methods, business logic
- Test: Public API behavior, edge cases, error handling
- Example: Testing `CssProcessor.scope_selectors`, `StylesheetRegistry.register`, `Component#component_scope`

### Testing Workflow

1. Plan First: Think carefully about what tests should be written for the given scope/feature
2. Isolate Dependencies: Use mocks/stubs for external services or Rails-specific functionality
3. Minimal Scope: Start with essential tests, add edge cases only when specifically requested
4. DRY Principles: Review `spec/support/` for existing shared examples and helpers before duplicating code

### Test Data Management

#### Let/Let! Usage

- `let`: Lazy evaluation - only creates when accessed; use by default
- `let!`: Eager evaluation - creates immediately; use when laziness causes issues
- Keep `let` blocks close to where they're used
- Avoid creating unused data with `let!`

#### Test Data for StyleCapsule

Since this is a gem library (not a Rails app), test data is typically:
- Simple strings for CSS content
- Mock objects for Rails view context
- Test doubles for Phlex components
- No database fixtures or factories needed

#### Test Output Directory Configuration

Important: Tests are configured to use a temporary directory for CSS file writing to avoid creating directories in the project root.

- `CssFileWriter` is automatically configured in `spec_helper.rb` to use a temporary directory (`/tmp/style_capsule_spec_*`)
- Individual tests that need a specific output directory should configure it explicitly using `Dir.mktmpdir`
- Tests should clean up their output directories in `after` blocks
- The test suite automatically cleans up the default test output directory after all tests complete

Example:
```ruby
RSpec.describe StyleCapsule::CssFileWriter do
  let(:test_output_dir) { Pathname.new(Dir.mktmpdir) }

  before do
    StyleCapsule::CssFileWriter.configure(output_dir: test_output_dir)
  end

  after do
    StyleCapsule::CssFileWriter.clear_files
    FileUtils.rm_rf(test_output_dir) if Dir.exist?(test_output_dir)
  end
end
```

Example:

```ruby
RSpec.describe StyleCapsule::CssProcessor do
  let(:css_content) { ".section { color: red; }" }
  let(:scope_id) { "abc123" }

  it "scopes CSS selectors" do
    result = described_class.scope_selectors(css_content, scope_id)
    expect(result).to include('[data-capsule="abc123"]')
  end
end
```

### Shared Contexts

- Use `spec/support/` for shared examples, custom matchers, and test helpers
- Create shared contexts for truly shared behavior across multiple spec files
- Scope helpers appropriately using `config.include` by spec type

### Isolation Best Practices

#### When to Isolate

- Rails-specific functionality (ActionView, Rails::Railtie) -> stub or mock
- External dependencies -> stub to avoid requiring full Rails stack
- Nondeterminism (random, time, UUIDs) -> stub to deterministic values
- Thread-local storage -> clear between tests

#### When NOT to Isolate

- Pure Ruby logic (CSS processing, string manipulation)
- Simple data transformations
- Where integration tests provide clearer coverage

#### Isolation Techniques

- Verifying Doubles: Prefer `instance_double`, `class_double` over plain `double` to catch interface mismatches
- Stubs: `allow(obj).to receive(:method).and_return(value)` for replacing behavior
- Spies: `expect(obj).to have_received(:method).with(args)` for verifying side effects
- Time Stubs: Use `travel_to` or `Timecop` for deterministic time-dependent tests
- Sequential Returns: `and_return(value1, value2)` for modeling retries and fallbacks

#### Isolation Rules

1. Preserve Public Behavior: Test via public API, never test private methods directly
2. Scope Narrowly: Keep stubs local to examples; avoid global state and `allow_any_instance_of`
3. Use Verifying Doubles: Prefer `instance_double`, `class_double` over plain doubles
4. Assert Outcomes: Focus on behavior, not internal call choreography

### Example Test Patterns

#### Testing Module Methods

```ruby
RSpec.describe StyleCapsule::CssProcessor do
  describe ".scope_selectors" do
    it "scopes simple class selectors" do
      css = ".section { color: red; }"
      result = described_class.scope_selectors(css, "abc123")
      expect(result).to include('[data-capsule="abc123"] .section')
    end
  end
end
```

#### Testing Concerns/Modules

```ruby
RSpec.describe StyleCapsule::Component do
  let(:component_class) do
    Class.new do
      include StyleCapsule::Component

      def component_styles
        ".section { color: red; }"
      end
    end
  end

  it "generates scope ID" do
    component = component_class.new
    expect(component.component_scope).to be_a(String)
  end
end
```

#### Testing with Rails Dependencies

```ruby
RSpec.describe StyleCapsule::Helper do
  let(:helper_class) do
    Class.new do
      include StyleCapsule::Helper

      def content_tag(name, content, options = {})
        # Mock implementation
      end
    end
  end

  it "scopes CSS content" do
    helper = helper_class.new
    result = helper.style_capsule(".test { color: red; }") do
      '<div>Content</div>'
    end
    expect(result).to include('[data-capsule=')
  end
end
```

#### Testing Thread-Local Storage

```ruby
RSpec.describe StyleCapsule::StylesheetRegistry do
  before do
    described_class.clear  # Clear thread-local storage
  end

  it "registers stylesheets per thread" do
    described_class.register("stylesheets/test")
    expect(described_class.any?).to be true
  end
end
```

### Anti-Patterns to Avoid

- Testing implementation details over behavior
- Over-testing edge cases without being asked
- Testing Rails framework features
- Not clearing thread-local state between tests
- Creating unnecessary test doubles when simple values suffice
- Testing private methods directly

### Coverage Goals

- Aim for comprehensive coverage of public APIs
- Test edge cases (empty strings, nil values, special characters)
- Test error conditions and boundary cases
- Focus on behavior that matters to users of the gem

