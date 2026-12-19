# Response lifetime and memory

## Decisions

Started 2026-12-19 10:33 UTC on arm64 Darwin, Ruby 4.0.2. The reference is the uncommitted delivery work on 83d0606. Capture lib before changes. Follow RFC 0005 and keep host-owned streaming. No new public setting or truncation threshold. No dependency changes.

Read-only audit of response production, registration, conversion and completion, ranked before repair.

1. High, suspected cross-request state. A stream bypasses consumption but nobody observes Rack completion. Exercise a later reply on the same worker, cancellation, late registration, a callback on a different Fiber and replaced request state. Preserve the host's body and view of pending entries until completion.
2. High, observed unconditional join of convertible chunks. Measure transient memory for large body suffixes, fragments and long heads. Include split UTF-8 bytes and ambiguous boundaries. Check bytes and lengths against a reference independent of the scanner.
3. Medium, pending state is captured even before knowing whether the response may be rewritten. Check partial hijack, failures before ownership transfer, malformed chunk encodings, and short replies without pending CSS.
4. Medium, check long-run cardinality and recovery on the cache and registry with repeated local work. No live traffic. These operations have no person identifiers, network, database, queue, external device, or UI.

Separate two experiments. The pressure ladder varies body size only. The soak varies request count at fixed size, including errors and alternating response types. Do not mix their measurements.

## Effects

### Response boundaries

Five failures in 25 examples confirmed leakage after a sent stream and a cancelled stream, loss of cleanup on a different Fiber, attempted rewriting under partial hijack, and a missed close when view creation raised. The first fix caused excluded streams without callbacks to retain state. The extra regression failed and the second fix restored cleanup. The caller still owns non-convertible bodies. Completion clears the captured request maps, never a lookup on the Fiber running the callback. A late callback after clear cannot erase a replacement map. The tests exercise both sides of that identity check. Without rack.response_finished, the host remains responsible for ending the scope of streaming HTML.

The [large response cases](../../spec/style_capsule/large_response_spec.rb) initially had four failures. The old rewrite copied large tails and could raise on incompatible encodings or invalid text bytes. Check the original byte sequence with one insertion, preservation of untouched trailing chunks and output length. Vary tag cuts, quoted attributes, comments, incomplete elements and four raw-text endings. Coverage exposed a test using only oversized blocks. Split its opening padding into two 8192-byte blocks to reach the raw-text continuation.

The [chunk handler](../../lib/style_capsule/response_chunks.rb) uses a 16 KiB threshold, not a document size limit. Single large strings split at the insertion. The initial multi-chunk probe reads less than 32 KiB. Only a confirmed unfinished raw-text element without a possible partial delimiter can skip chunks with no opening angle bracket. Add skipped bytes back to the insertion offset. Ambiguous heads may still require a full join. The Rack body's own conversion may already hold a full response in memory. No change to public configuration or streaming body identity.

### Load experiment

Started 10:33 and finished measurements by 10:47 UTC. The [runner instructions](../../spec/README.md#response-memory-and-lifetime) describe the fixture and replay. Capture the reference before repairs with mkdir -p tmp/stream-base/benchmarks and cp -R lib tmp/stream-base/. Copy probes to it with cp benchmarks/{pressure,soak,responses,delivery}.rb tmp/stream-base/benchmarks/. A clean 83d0606 checkout omits the previous uncommitted delivery changes.

The [raw reports](../../benchmarks/20261219_responses.jsonl) include each command, load, all 237 process samples, per-series medians and gate outcomes. Temporary proposals are recorded under sbase and sproposal. Save sbase stdout as tmp/pressure-sbase.json for intermediate gates. tmp/responses-candidate.json was identical to [the accepted limits](../../benchmarks/responses_limits.json). The baseline and intermediate source trees are local snapshots. Future comparisons should use the same scripts against both endpoints.

Initial SCENARIO=responses ruby benchmarks/pressure.rb --self-test produced 17, 27, 37, 47 microseconds for single, split, fragment, long_head. Direct values were 21, 18, 12, 94 with 0.697 ms wall and 0.707 ms CPU. Final direct values were 8, 21, 11, 24 with 0.526 ms wall and 0.528 ms CPU. The output check covers both sides of the size threshold. SCENARIO=delivery ruby benchmarks/pressure.rb --self-test produced 15, 25, 35, 45. ruby benchmarks/pressure.rb --self-test produced 11, 22, 33, 44.

Run ssmall used 64 blocks and sbase used 512 blocks per stage. Each block adds 4096 bytes. Reference limits used median times 1.15 rounded up. The new proposal exceeded the original allocation ceiling, so keep 885. Timing limits of 35, 80, 60 and 300 microseconds and 4 ms each for wall and CPU leave room for variation at this scale. The process_lifetime peak RSS ceiling is 36000000 bytes. All timing and RSS limits tighten the original sbase proposal. No previous gate changed. Local in-memory fixtures generate no persistent cache files. Network is not_in_scope. CPU time is the energy proxy.

Trials s1 through s16 used three fresh processes each. Each sample warms the four stages once and times ten batches. Alternate order on successive samples. Nearest-rank p95 is the slowest of ten observations. Recheck the small delivery gate separately in trials 15 and 16. The median for each primary series and the focused example count follow. Failed gates kept the episode open. Revert 15 after the small delivery regression. The first two repairs are established by lifecycle checks. The timed fixture has no streaming bodies.

1. Skip collection on stream pass-through. Bind completion to the original maps, exclude hijack and close on view failure. allocations 769. Check 1 passed 25. Gate failed on single_p95_us, fragment_p95_us, long_head_p95_us, wall_ms, cpu_ms.
2. Classify excluded responses before collecting pending entries. Keep late registration cleanup for excluded streams. allocations 769. Check 1 passed 26. Gate passed.
3. Split a large single response around the insertion and retain the trailing bytes by slice. single_p95_us 21. Check 2 passed 4. Gate failed on long_head_p95_us.
4. Keep the ordinary join and handle incompatible chunk encodings using a binary buffer. split_p95_us 376. Check 3 passed 4. Gate failed on long_head_p95_us.
5. Locate an early head in a prefix and splice only the affected chunk. Reuse untouched chunks. split_p95_us 43. Check 4 passed 92. Gate failed on long_head_p95_us, allocations.
6. Distinguish a real body opener from an incomplete prefix to skip headless tails. fragment_p95_us 19. Check 5 passed 136. Gate failed on long_head_p95_us, allocations.
7. Avoid clearing request storage twice and skip per-chunk iteration for a single source. allocations 1229. Check 4 passed 92. Gate failed on long_head_p95_us, allocations.
8. On an incomplete raw-text element, skip whole chunks without a possible closing tag and keep the original byte offset. long_head_p95_us 150. Check 5 passed 137. Gate failed on allocations.
9. Normalize the scanner capture once in place for body and raw-text checks. allocations 1079. Check 5 passed 137. Gate failed on allocations.
10. Insert a separate tag chunk at an existing cut without empty slices or range objects. allocations 949. Check 4 passed 93. Gate failed on allocations.
11. Use ASCII case conversion for the four raw-text element names and body. allocations 809. Check 5 passed 137. Gate passed.
12. Bound the first probe even if an individual suffix chunk is huge. Append raw bytes without building a prefix array. peak_bytes 31375360. Check 4 passed 94. Gate passed.
13. Compute final length as original bytes plus inserted bytes without summing the output a second time. split_p95_us 30. Check 4 passed 94. Gate passed.
14. Return the yielded tuple directly and avoid a nonlocal return for each rewrite. allocations 839. Check 4 passed 94. Gate passed.
15. Inline the small-body branch and pass the block on only when rewriting a large response. rack_p95_us 1999. Check 4 passed 94. Gate failed on rack_p95_us.
16. After reverting 15, avoid materializing empty request maps for CurrentAttributes reads and defer recreation until first write. rack_p95_us 1780. Check 6 passed 121. Gate passed.

Focused commands in order of first use follow. Additional gates and failed checks remain in the raw reports. The earlier small delivery probes sdelivery and sdfinal exceeded rack_p95_us at 2103 and 1903 against 1900. Trial 16 and the final run passed.

```text
1  bundle exec rspec spec/style_capsule/stream_completion_spec.rb spec/style_capsule/response_lifecycle_spec.rb spec/style_capsule/head_injection_middleware_spec.rb --format progress
2  bundle exec rspec spec/style_capsule/stream_completion_spec.rb spec/style_capsule/response_lifecycle_spec.rb spec/style_capsule/head_injection_middleware_spec.rb --format progress spec/style_capsule/large_response_spec.rb -e 'single large' -e 'fragments and misleading' -e 'reads one buffer' -e 'actual head boundary'
3  bundle exec rspec spec/style_capsule/stream_completion_spec.rb spec/style_capsule/response_lifecycle_spec.rb spec/style_capsule/head_injection_middleware_spec.rb --format progress spec/style_capsule/large_response_spec.rb -e 'encoding' -e 'response bytes' -e 'encoded Rack' -e 'byte split' -e 'actual head boundary'
4  bundle exec rspec spec/style_capsule/stream_completion_spec.rb spec/style_capsule/response_lifecycle_spec.rb spec/style_capsule/head_injection_middleware_spec.rb --format progress spec/style_capsule/large_response_spec.rb spec/style_capsule/stylesheet_registry_spec.rb
5  bundle exec rspec spec/style_capsule/stream_completion_spec.rb spec/style_capsule/response_lifecycle_spec.rb spec/style_capsule/head_injection_middleware_spec.rb --format progress spec/style_capsule/large_response_spec.rb spec/style_capsule/stylesheet_registry_spec.rb spec/style_capsule/standalone_helper_spec.rb
6  bundle exec rspec spec/style_capsule/stream_completion_spec.rb spec/style_capsule/response_lifecycle_spec.rb spec/style_capsule/head_injection_middleware_spec.rb --format progress spec/style_capsule/large_response_spec.rb spec/style_capsule/stylesheet_registry_spec.rb spec/style_capsule/stylesheet_registry_{fallback,standalone}_spec.rb spec/style_capsule/fiber_isolation_spec.rb spec/style_capsule/registry_transitions_spec.rb
```

At 512 blocks the nine-process reference sref failed every tightened series except allocations. The final saccepted passed with 1.594 ms wall versus 12.111, 1.597 ms CPU versus 12.067, and 31080448 peak bytes versus 90963968. Allocations rose from 769 to 799. This comparison is for the synthetic four-stage batch, with repeated blocks shared in the fixture. The 15-process sdaccepted and scaccepted runs passed the existing delivery and scoping checks. Stop after these independent checks.

### Soak and negative control

The reference stopped after zero-based request 1 with pending styles in both ruby tmp/stream-base/benchmarks/soak.rb 10 and ruby tmp/stream-base/benchmarks/soak.rb 100. The [soak observations](../../benchmarks/20261219_soak.csv) record a 10-batch pilot, two 100-batch checks and the final guarded run. One process handled a million sequential requests per full run. Each 10000-request checkpoint included a full garbage collection. These are observations over request count, not a timer-based endurance or production concurrency claim.

The first version checked output and cardinality but a deliberate retained-reply control grew by 174000 live slots after warmup and still passed. A single live slot per 100 additional requests is the local growth budget, checked from batch five with batch two as the reference. The same control now exits 1 at 50000 requests. Use this isolated process to replay it.

```bash
ruby -r./benchmarks/pressure -r./lib/style_capsule/head_injection_middleware -e '
module RetainEachReply
  def call(env)
    super.tap { |reply| (@kept ||= []) << reply }
  end
end
StyleCapsule::HeadInjectionMiddleware.prepend(RetainEachReply)
ARGV.replace(["5"])
load "benchmarks/soak.rb"'
```

The final run retained 34695 to 34696 live heap slots after warmup. Peak RSS reached 28442624 bytes. All 100 checkpoints had 256 cache entries and the eager link. A cache clear then one new request left one entry. No pending styles remained. A slot threshold cannot exclude growth in bytes per object, native allocations or delayed cleanup outside this fixture.

### Validation

```text
bundle exec rspec spec/style_capsule/{stream_completion,large_response,response_lifecycle,head_injection_middleware}_spec.rb --format progress  (34 passed)
bundle exec rspec --format progress  (590 passed)
BUNDLE_GEMFILE=gemfiles/rails72.gemfile bundle exec rspec --format progress  (590 passed)
BUNDLE_GEMFILE=gemfiles/rails8ruby34.gemfile bundle exec rspec --format progress  (590 passed)
BUNDLE_GEMFILE=gemfiles/rails8ruby4.gemfile bundle exec rspec --format progress  (590 passed)
POLYRUN_COVERAGE=1 bundle exec polyrun parallel-rspec --workers 5 --merge-failures  (five workers, exit 0)
bundle exec polyrun report-coverage -i coverage/merged.json  (1359 of 1382 lines, 98.34%)
bundle exec rubocop --cache false --format simple  (75 files clean)
bundle exec rbs validate  (exit 0)
RBENV_VERSION=3.4.13 ruby -Ilib -rstyle_capsule -r./benchmarks/responses -e 'Responses.validate_outputs; puts RUBY_DESCRIPTION'  (standalone fixtures passed)
SAMPLES=9 SCENARIO=responses ruby benchmarks/pressure.rb --gate 512 benchmarks/responses_limits.json  (passed)
SAMPLES=15 SCENARIO=delivery ruby benchmarks/pressure.rb --gate 192 benchmarks/delivery_candidate.json  (passed)
SAMPLES=15 ruby benchmarks/pressure.rb --gate 192 benchmarks/pressure_limits.json  (passed)
ruby benchmarks/soak.rb 100  (passed)
git diff --check  (exit 0)
```

The full appraisal runs used Ruby 4.0.2. RBENV_VERSION=3.4.13 BUNDLE_GEMFILE=gemfiles/rails8ruby34.gemfile bundle check reported missing gems. Only the standalone response fixtures ran on Ruby 3.4.13. No interactive UI changed. Reviewed the README and testing instructions as text. No rendered narrow-screen assessment.

The previous delivery package predates this work. gem build style_capsule.gemspec --output tmp/stream-before.gem produced 79872 bytes. Remeasure the final package externally because it includes this record.

```bash
gem build style_capsule.gemspec --output tmp/stream-after.gem && wc -c tmp/stream-{before,after}.gem && ruby -rrubygems/package -e 'package = Gem::Package.new("tmp/stream-after.gem"); p package.verify; p package.spec.files.size; p package.spec.files.grep(/response_chunks/)'
```

## Next

Measure a real host's conversion and completion behavior before setting any absolute response limit. A host without the completion hook must clear streaming request state itself. The scanner has no browser recovery model. Test malformed or unusually large head content against actual host traffic before proposing a different fallback.

## Source

- [Earlier delivery audit](20261219120131_delivery-and-reload-pressure.md) and [RFC 0005](../../rfcs/0005-stylesheet-registry.md)
- [Completion checks](../../spec/style_capsule/stream_completion_spec.rb) and [soak](../../benchmarks/soak.rb)
- Rack SPEC.rdoc in the installed bundle, sections rack.response_finished, Partial Hijack and The Body
