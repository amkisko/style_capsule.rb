# Delivery and reload audit

## Decisions

Started at 10:01 UTC on 2026-12-19, arm64 Darwin, Ruby 4.0.2. The baseline is the local 2.0.5 preparation at 83d0606 with the earlier scoping work present. Copied lib into tmp/delivery-base before implementation. Leave the existing release work alone.

The [previous pressure run](20261219114421_executable-properties-pressure.md) did not cross the adapter, disk or Rack lifecycle boundaries under load. The [earlier review](../reviews/20261103150931_engineering-prose-release-audit.md) deferred class cache concurrency, style evaluation and path revalidation. Probe these ranked candidates before repair.

1. High, Rack delivery. Test lowercase fields, bodies closed by conversion, fragments, skipped replies, stale validators and an apparent closing tag inside head text. The existing array fixtures cannot reveal a second read.
2. High, file delivery. Interrupt replacement of a valid style and remove a generated file between renders. Check that the next registration can serve a complete file or use inline CSS.
3. Medium, components. Try a value that changes on each evaluation and a class cache clear during computation. Verify rendered values and bounded reuse after duplicate fills.
4. Medium, reload. Exercise actual development preparation with named and replaced classes. Check whether process entries can outlive their class.
5. Pressure hypotheses. Count discarded pending lists, duplicate Rack traversals, repeated selector work, duplicate registry indexes, per-link options and class scans. Use local stepped load and replay deterministic schedules. No remote service or dependency change.

## Effects

The [replay guide](../../spec/README.md#delivery-and-reload-checks) defines the properties. Findings below are observed on local fixtures. There was no interactive UI change or device, worker, remote service, queue or database in the path. Review covered the README and test guide as text. No rendered narrow-screen assessment.

- Rack initially failed five cases. Additional failures included UTF-8 bytes split across binary chunks, stale Last-Modified, an ambiguous media type, a body conversion that clears request state and a controller that cannot create a view. Snapshot registrations before conversion. Per Rack SPEC.rdoc in the installed bundle, a convertible body owns its close. Keep its chunks on an unchanged response. Check mixed file and inline output against the controller asset helper.
- A comment became active CSS and the last incomplete style opener vanished. Verify 24 combinations against explicit CSS. Both helpers and the head injector now share [one scanner](../../lib/style_capsule/markup_scanner.rb). Mutating a returned helper string, writer path or view argument previously changed later output, including a duplicate .css extension.
- The [file specs](../../spec/style_capsule/css_file_writer_spec.rb) initially failed six publication cases. Cleanup expanded brackets in a directory name and deleted a sibling's stylesheet. Old open readers observed new bytes. Interrupted replacement, a stale path after deletion, a changed filename and a directory posing as a file also failed. Publish by same-directory rename, verify reader contents and permissions, inject ENOSPC and verify no staging debris. Default lookup without Rails or configuration failed separately.
- A warm path now costs one regular-file metadata check per lookup instead of zero. The trace below counted 192 File.file? calls for 192 hits, with zero File.read calls in either version. This is a Ruby call budget. File presence cannot guarantee unchanged content or prevent deletion after the check. Rename protects concurrent readers on this local filesystem. It does not guarantee persistence through a machine crash. Static assets are regenerated from class styles with style_capsule:build.
- Both adapters rendered the third style value instead of the first. They now resolve one value and its source together. Repeating a key at capacity left 255 entries instead of 256. A queued render refilled a cleared cache. Keep short map operations under a common mutex and compare map identity after processing outside the lock. A changed caller string also affected the configured capsule. Recheck that anonymous classes pick up their assigned names.
- Real development preparation first left class CSS stale, then shared inline CSS. Both are now cleared. Registration during iteration raised and same-name replacements accumulated. Iterate over a snapshot and unregister by identity. This bounds replacements per name, not the number of unique names. A coverage gap led to [a real ViewComponent build](../../spec/style_capsule/component_builder_spec.rb). The builder resolved the adapter module instead of the top-level framework. It reported completion without writing the expected file.
- The existing nesting gate failed on timing. The short brace oracle then found the minimal counterexample `}{`. Check every prefix, skip rebuilding rules on sheets without an at-sign and retain structural validation. The 252 generated cases and existing processor tests passed. This checks structural braces in the tested grammar only.

### Pressure

Finished measuring at 10:23 UTC. The [delivery samples](../../benchmarks/20261219_delivery.csv) and [scoping samples](../../benchmarks/20261219_scoping.csv) contain individual fresh processes. Alternating order, ten measured batches each, nearest-rank p95 is the maximum of ten. Stage readings in microseconds, wall and CPU in ms, allocations in objects and process_lifetime peak RSS in bytes. CPU is the energy proxy. In-memory fixtures used no persistent cache space. Network is not_in_scope. The file probe uses a temporary directory separately. The [release preparation](../changelogs/20261219120000_release-2-0-5.md) predates these changes. Its test and package measurements describe the earlier tree.

Initial SCENARIO=delivery ruby benchmarks/pressure.rb --self-test produced 15, 25, 35, 45. Its direct readings were 475, 219, 474, 299 with 5.541 ms wall and 5.543 ms CPU. A deliberately empty component method passed the timing calibration. Added independent two-unit output checks and observed the same mutation fail with missing components. Copied both scripts into the reference tree again. Final direct readings were 97, 35, 22, 74 with 2.158 ms wall and 2.162 ms CPU. The original ruby benchmarks/pressure.rb --self-test separated 11, 22, 33, 44 with direct readings 987, 74, 37, 31 and 2.932 ms wall, 2.929 ms CPU.

Trial runs d1 through d27 used SCENARIO=delivery ruby benchmarks/pressure.rb --gate 192 tmp/pressure-dbase.json, three fresh processes per trial. Save dbase stdout to that path to replay. Initial proposed limits in column order were 2144, 915, 1391, 1900, 46, 46, 173786, 36759962. Each is the ceiling of 1.15 times the initial median. The tighter [candidate](../../benchmarks/delivery_candidate.json) is also the file called tmp/delivery-target.json below. It kept the component, manifest and Rack limits and tightened pending polls, wall, CPU, allocations and RSS. Do not promote the noisier dpropose numbers. The previous CSS limits stayed unchanged.

### Changes and focused proofs

Every failed gate kept the trial open. Reverted 17 and 21 before the following trials. The added byte search increased allocations and the alternate clear duplicated backend selection without a convincing gain. Trial 22 introduced the shared scanner after the separate disk and builder regressions. Helper isolation followed that trial. The existing nesting gate had its own repair between 24 and 25. Intermediate states were local. Use the same probe for both endpoints. A trial median does not establish an isolated speedup.

1. Stop at the first nonempty request bucket. pending_p95_us 521. Check 1 passed. Gate failed manifest, rack.
2. Use a single Rack conversion and return its chunks on an unchanged body. rack_p95_us 1655. Check 2 passed. Gate failed manifest.
3. Classify replies before buffering and replace stale representation fields only on rewrite. rack_p95_us 1791. Check 3 passed. Gate passed.
4. Scan the head once by byte offset and skip quoted attributes, comments and raw text. rack_p95_us 1536. Check 4 passed. Gate passed.
5. Overlay request options in eager order without a composite key per path. manifest_p95_us 1200. Check 1 passed. Gate failed manifest.
6. Skip building an option list for plain fallback links. manifest_p95_us 992. Check 1 passed. Gate failed manifest.
7. Recognize parent segments without allocating a list on each path. manifest_p95_us 1029. Check 5 passed. Gate failed manifest.
8. Build one plain fallback string per link and mark the final joined buffer safe once. manifest_p95_us 492. Check 1 passed. Gate passed.
9. Resolve content and source once per render in both adapters. component_p95_us 1560. Check 6 passed. Gate failed rack.
10. Use insertion order of the class cache itself so repeated fills cannot evict other keys. allocations 106978. Check 7 passed. Gate failed rack.
11. Synchronize cache lookup and publication, using hash identity to discard pre-clear fills. component_p95_us 1363. Check 8 passed. Gate failed rack.
12. Match stale response fields without allocating a lowercased copy for every header. rack_p95_us 1972. Check 4 passed. Gate failed manifest, rack.
13. Read pending entries once before Rack conversion can clear request storage. rack_p95_us 1890. Check 9 passed. Gate failed component, manifest.
14. Keep one generated ID per current class name and give each render its own string. component_p95_us 2312. Check 10 passed. Gate failed component, manifest, rack.
15. Remove the second keyword expansion for each request path. manifest_p95_us 1189. Check 1 passed. Gate failed manifest, rack.
16. Use Symbol#name and a blank check without allocating a stripped string for namespace lookup. manifest_p95_us 797. Check 1 passed. Gate failed rack.
17. Use the byte offset directly if the first significant token closes the head. rack_p95_us 2895. Check 9 passed. Gate failed component, manifest, rack.
18. After reverting 17, iterate entries directly and delimit tags using the output buffer. rack_p95_us 2241. Check 9 passed. Gate failed component, manifest, rack.
19. Autoload the file writer on first use to leave disk support out of memory-only renders. peak_bytes 30523392. Check 11 passed. Gate failed manifest, rack.
20. Use the fresh tag buffer directly for Rack insertion while keeping helper output HTML safe. rack_p95_us 2409. Check 9 passed. Gate failed component, manifest, rack.
21. Resolve request storage once when clearing both maps at end of response. rack_p95_us 2326. Check 12 passed. Gate failed manifest, rack.
22. Share the markup scan, dispatch by byte and reuse a fixed set of raw-text terminators. rack_p95_us 2233. Check 13 passed. Gate failed manifest, rack.
23. Keep validated paths frozen as hash keys and give view helpers a mutable copy. manifest_p95_us 450. Check 14 passed. Gate failed rack.
24. Insert into the freshly joined response buffer, preserving caller-owned HTML and Rack chunks. rack_p95_us 2114. Check 9 passed. Gate failed rack.
25. Select CurrentAttributes from the fixed superclass once and keep Fiber mode dynamic. rack_p95_us 2067. Check 15 passed. Gate failed rack.
26. Avoid constructing a Rails view for inline-only responses. Synthetic Rack fixture has no controller. rack_p95_us 2075. Check 9 passed. Gate failed rack.
27. Stop reconsidering plain tag characters when there is no quoted attribute. rack_p95_us 1893. Check 16 passed. Gate passed.

The following commands are numbered in the order of first use. All listed checks passed after the respective repairs.

```text
1  bundle exec rspec spec/style_capsule/registry_transitions_spec.rb spec/style_capsule/stylesheet_registry_spec.rb --format progress
2  bundle exec rspec spec/style_capsule/response_lifecycle_spec.rb spec/style_capsule/head_injection_middleware_spec.rb --format progress -e 'reads one buffer' -e 'HeadInjectionMiddleware passes' -e 'updates Content-Length'
3  bundle exec rspec spec/style_capsule/response_lifecycle_spec.rb spec/style_capsule/head_injection_middleware_spec.rb --format progress --exclude-pattern 'nothing' -e 'lowercase Rack' -e 'excluded representations' -e 'exceptions and preserves' -e 'chunked' -e 'non-bufferable' -e 'Content-Length'
4  bundle exec rspec spec/style_capsule/response_lifecycle_spec.rb spec/style_capsule/head_injection_middleware_spec.rb --format progress
5  bundle exec rspec spec/style_capsule/registry_transitions_spec.rb spec/style_capsule/stylesheet_registry_spec.rb spec/style_capsule/asset_path_spec.rb --format progress
6  bundle exec rspec spec/style_capsule/component_spec.rb spec/style_capsule/view_component_spec.rb spec/integration --format progress
7  bundle exec rspec spec/style_capsule/cache_lifecycle_spec.rb spec/style_capsule/class_registry_spec.rb --format progress -e 'counts distinct'
8  bundle exec rspec spec/style_capsule/component_spec.rb spec/style_capsule/view_component_spec.rb spec/integration --format progress && bundle exec rspec spec/style_capsule/cache_lifecycle_spec.rb spec/style_capsule/class_registry_spec.rb --format progress -e 'earlier render' -e 'counts distinct'
9  bundle exec rspec spec/style_capsule/response_lifecycle_spec.rb spec/style_capsule/head_injection_middleware_spec.rb --format progress spec/style_capsule/stylesheet_registry_spec.rb
10  bundle exec rspec spec/style_capsule/cache_lifecycle_spec.rb spec/style_capsule/class_registry_spec.rb --format progress && bundle exec rspec spec/style_capsule/component_spec.rb spec/style_capsule/view_component_spec.rb spec/integration --format progress
11  bundle exec rspec spec/style_capsule/css_file_writer_spec.rb spec/style_capsule/css_file_writer_fallback_spec.rb spec/tasks/style_capsule_rake_spec.rb --format progress
12  bundle exec rspec spec/style_capsule/response_lifecycle_spec.rb spec/style_capsule/head_injection_middleware_spec.rb --format progress spec/style_capsule/stylesheet_registry_spec.rb spec/style_capsule/fiber_isolation_spec.rb spec/style_capsule/stylesheet_registry_standalone_spec.rb
13  bundle exec rspec spec/style_capsule/response_lifecycle_spec.rb spec/style_capsule/head_injection_middleware_spec.rb --format progress spec/style_capsule/stylesheet_registry_spec.rb && bundle exec rspec spec/style_capsule/standalone_helper_spec.rb spec/style_capsule/helper_spec.rb spec/style_capsule/fiber_isolation_spec.rb --format progress -e 'extracts complete'
14  bundle exec rspec spec/style_capsule/registry_transitions_spec.rb spec/style_capsule/stylesheet_registry_spec.rb --format progress spec/style_capsule/asset_path_spec.rb
15  bundle exec rspec spec/style_capsule/response_lifecycle_spec.rb spec/style_capsule/head_injection_middleware_spec.rb --format progress spec/style_capsule/stylesheet_registry_spec.rb spec/style_capsule/fiber_isolation_spec.rb spec/style_capsule/stylesheet_registry_standalone_spec.rb spec/style_capsule/stylesheet_registry_fallback_spec.rb
16  bundle exec rspec spec/style_capsule/response_lifecycle_spec.rb spec/style_capsule/head_injection_middleware_spec.rb --format progress spec/style_capsule/stylesheet_registry_spec.rb && bundle exec rspec spec/style_capsule/standalone_helper_spec.rb spec/style_capsule/helper_spec.rb spec/style_capsule/fiber_isolation_spec.rb --format progress
```

### Comparisons

Names match the CSV run column. Stage order for delivery is component, manifest, pending and Rack. For scoping it is patch, simple, nest and head. The four aggregate columns follow in the order above. dverify and dcompare both failed six timing gates during a period of elevated host load. In a separate trace, some slow Rack batches coincided with garbage collection. Keep the samples. No production or latency guarantee follows from these medians.

```text
dsmall  SCENARIO=delivery ruby benchmarks/pressure.rb --measure 48
  1110 280 159 1036 11.427 11.401 38078 30457856  observed
dbase  SAMPLES=5 SCENARIO=delivery ruby benchmarks/pressure.rb --propose 192
  1864 795 1209 1652 39.322 39.212 151118 31965184  observed
dpropose  SAMPLES=7 SCENARIO=delivery ruby benchmarks/pressure.rb --propose 192
  1962 659 495 2109 33.523 33.296 87658 31571968  observed
dverify  SAMPLES=11 SCENARIO=delivery ruby benchmarks/pressure.rb --gate 192 tmp/pressure-dbase.json
  11457 4301 2639 9643 122.358 56.898 85738 30638080  failed component_p95_us,manifest_p95_us,pending_p95_us,rack_p95_us,wall_ms,cpu_ms
dcompare  SAMPLES=11 SCENARIO=delivery ruby tmp/delivery-base/benchmarks/pressure.rb --gate 192 tmp/pressure-dbase.json
  4902 1990 2110 3913 65.182 51.289 151118 32145408  failed component_p95_us,manifest_p95_us,pending_p95_us,rack_p95_us,wall_ms,cpu_ms
dbcheck  SAMPLES=7 SCENARIO=delivery ruby tmp/delivery-base/benchmarks/pressure.rb --gate 192 tmp/pressure-dbase.json
  2152 1073 876 1852 42.19 41.418 151118 32391168  failed component_p95_us,manifest_p95_us
ddcheck  SAMPLES=7 SCENARIO=delivery ruby benchmarks/pressure.rb --gate 192 tmp/pressure-dbase.json
  2318 1363 484 2426 35.268 34.832 85738 30752768  failed component_p95_us,manifest_p95_us,rack_p95_us
dtbase  SAMPLES=9 SCENARIO=delivery ruby tmp/delivery-base/benchmarks/pressure.rb --gate 192 tmp/delivery-target.json
  1744 760 1111 2214 40.57 40.452 151118 32964608  failed pending_p95_us,rack_p95_us,wall_ms,cpu_ms,allocations
dtfix  SAMPLES=9 SCENARIO=delivery ruby benchmarks/pressure.rb --gate 192 tmp/delivery-target.json
  1398 1101 431 2368 32.67 32.544 85738 30670848  failed manifest_p95_us,rack_p95_us
dfbase  SAMPLES=9 SCENARIO=delivery ruby tmp/delivery-base/benchmarks/pressure.rb --gate 192 tmp/delivery-target.json
  1765 885 1042 1664 39.442 39.292 151118 32129024  failed allocations
dffix  SAMPLES=9 SCENARIO=delivery ruby benchmarks/pressure.rb --gate 192 tmp/delivery-target.json
  1565 505 475 2020 32.223 31.949 79978 30867456  failed rack_p95_us
dpost  SAMPLES=9 SCENARIO=delivery ruby benchmarks/pressure.rb --gate 192 tmp/delivery-target.json
  1778 413 409 1907 27.82 27.702 79978 30851072  failed rack_p95_us
dlast  SAMPLES=9 SCENARIO=delivery ruby benchmarks/pressure.rb --gate 192 tmp/delivery-target.json
  2603 497 455 2153 31.973 30.901 79978 31014912  failed component_p95_us,rack_p95_us
dref  SAMPLES=15 SCENARIO=delivery ruby tmp/delivery-base/benchmarks/pressure.rb --gate 192 benchmarks/delivery_candidate.json
  1923 858 785 2131 40.035 39.926 151118 32604160  failed rack_p95_us,wall_ms,allocations
dresult  SAMPLES=15 SCENARIO=delivery ruby benchmarks/pressure.rb --gate 192 benchmarks/delivery_candidate.json
  1489 461 401 1823 27.869 27.481 79978 30785536  passed
oldprobe  SAMPLES=7 ruby benchmarks/pressure.rb --gate 192 benchmarks/pressure_limits.json
  2211 796 721 264 26.445 26.189 109819 27820032  failed peak_bytes
oldafter  SAMPLES=7 ruby benchmarks/pressure.rb --gate 192 benchmarks/pressure_limits.json
  1754 1070 894 348 27.379 27.062 109819 25575424  failed nest_p95_us,head_p95_us
oldlast  SAMPLES=9 ruby benchmarks/pressure.rb --gate 192 benchmarks/pressure_limits.json
  1973 1216 832 285 26.984 26.675 109819 25526272  failed nest_p95_us
oldfinal  SAMPLES=9 ruby benchmarks/pressure.rb --gate 192 benchmarks/pressure_limits.json
  2051 1072 904 285 26.381 26.276 109819 25444352  failed nest_p95_us
oldnest  SAMPLES=7 ruby benchmarks/pressure.rb --gate 192 benchmarks/pressure_limits.json
  1569 1137 746 317 24.709 24.652 107869 25346048  passed
oldresult  SAMPLES=15 ruby benchmarks/pressure.rb --gate 192 benchmarks/pressure_limits.json
  1729 1484 580 256 25.04 25.008 107869 25411584  passed
```

Stop after the preselected 15-process comparison. dref failed on Rack time, wall time and allocations. dresult and oldresult passed. The new timing gate remains a local candidate because dlast and several shorter runs missed it. No ceilings were raised. A production concurrency or long soak claim would need independent evidence.

### Validation

The original snapshot was taken before edits with mkdir -p tmp/delivery-base/benchmarks and cp -R lib tmp/delivery-base/. Copy the current probes with cp benchmarks/{delivery,pressure}.rb tmp/delivery-base/benchmarks/. A clean checkout at 83d0606 alone lacks the earlier uncommitted changes. To compare future revisions, save the reference library before editing and recalibrate.

```bash
ruby -Ilib -rpathname -rstyle_capsule/css_file_writer -e '
Dir.mktmpdir do |dir|
  writer = StyleCapsule::CssFileWriter
  writer.configure(output_dir: dir)
  key = {component_class: String, capsule_id: "card"}
  writer.write_css(css_content: ".card{}", **key)
  counts = Hash.new(0)
  trace = TracePoint.new(:c_call) { |t| counts[t.method_id] += 1 if t.self == File }
  trace.enable { 192.times { raise unless writer.file_path_for(**key) } }
  p counts
end'
SCENARIO=delivery ruby -ractive_support -r./lib/style_capsule -r./benchmarks/delivery -e 'class Delivery; def component; ""; end; end; ARGV.replace(["--self-test"]); load "benchmarks/pressure.rb"'
```

The second command is the negative control and should fail. Additional validation on the final sources follows.

```text
bundle exec rspec spec/style_capsule/component_builder_spec.rb spec/tasks/style_capsule_rake_spec.rb --format progress  (34 passed)
bundle exec rspec spec/style_capsule/scoping_properties_spec.rb spec/style_capsule/css_processor_spec.rb --format progress  (63 passed)
bundle exec rspec spec/style_capsule/css_file_writer_spec.rb spec/style_capsule/css_file_writer_fallback_spec.rb spec/tasks/style_capsule_rake_spec.rb --format progress  (74 passed)
bundle exec rspec spec/style_capsule/standalone_helper_spec.rb spec/style_capsule/helper_spec.rb spec/style_capsule/fiber_isolation_spec.rb --format progress  (75 passed)
bundle exec rspec spec/style_capsule/{response_lifecycle,cache_lifecycle,class_registry,component_builder,css_file_writer,css_file_writer_fallback,standalone_helper,registry_transitions,scoping_properties}_spec.rb spec/integration --format progress  (206 passed)
bundle exec rspec --format progress  (575 passed)
BUNDLE_GEMFILE=gemfiles/rails72.gemfile bundle exec rspec --format progress  (575 passed)
BUNDLE_GEMFILE=gemfiles/rails8ruby34.gemfile bundle exec rspec --format progress  (575 passed)
BUNDLE_GEMFILE=gemfiles/rails8ruby4.gemfile bundle exec rspec --format progress  (575 passed)
POLYRUN_COVERAGE=1 bundle exec polyrun parallel-rspec --workers 5 --merge-failures  (exit 0)
bundle exec polyrun report-coverage -i coverage/merged.json  (1260 of 1284 lines, 98.13%)
bundle exec rubocop --cache false --format simple  (70 files clean)
bundle exec rbs validate  (exit 0)
bundle exec ruby usr/scripts/check_scoping.rb  (52 comparisons, zero mismatches)
git diff --check  (exit 0)
```

The CSV exports matched all 270 source observations and 48 sets of medians. Package verification succeeded with both scanners and 48 packaged paths. The original build used gem build style_capsule.gemspec --output tmp/delivery-before.gem (71680 bytes). Report the final size outside the packaged record because the gem includes this file.

```bash
gem build style_capsule.gemspec --output tmp/delivery-after.gem && wc -c tmp/delivery-{before,after}.gem && ruby -rrubygems/package -e 'package = Gem::Package.new("tmp/delivery-after.gem"); p package.verify; p package.spec.files.size; p package.spec.files.grep(/scanner/)'
```

All appraisals used the same installed Ruby. The default chromium launcher pointed to a missing executable. Set BROWSER to Chrome for Testing 130.0.6723.116. The sandbox blocked startup. Outside it Chrome warned about an unrecognized runtime flag but produced a complete report. That comparison covers computed selector outlines only.

## Next

Review timing stability on a quiet target host before adopting the candidate for automated enforcement. Recheck packaging before release. Streaming HTML remains host-managed. Full HTML buffering has no size cap. The scanner covers ordinary quoted attributes, comments and four text elements. Browser error recovery and nested template semantics are outside its model.

## Source

- [Pressure runner](../../benchmarks/pressure.rb) and [delivery fixture](../../benchmarks/delivery.rb)
- [Rack lifecycle](../../spec/style_capsule/response_lifecycle_spec.rb) and [cache schedules](../../spec/style_capsule/cache_lifecycle_spec.rb)
- [Nesting oracle](../../spec/style_capsule/scoping_properties_spec.rb) and [markup equivalence](../../spec/style_capsule/standalone_helper_spec.rb)
