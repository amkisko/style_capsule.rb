# Executable properties and pressure results

## Participants

Andrei Makarov (@amkisko)

## Decisions

Started 2026-12-19 09:44 UTC on 0afdab0, arm64 Darwin, Ruby 4.0.2. Follow the [pilot](../plans/20261219114149_executable-properties.md) and [initial findings](20261219114148_scoping-and-cache-counterexamples.md). Restore RFC 0003 and 0006 behavior. A Proc partitions the existing key and controls admission. An expired value cannot satisfy a read. No dependency change.

Read-only audit before remediation, highest priority first.

1. Reproduce the observed selector leaks, literal corruption, precedence change and blank limit bypass. Check nesting against the same lexical boundaries. Check style-element validation on transformed CSS too.
2. Reproduce stale cached output across both adapters and test entry expiry at equality. Reproduce standalone clock initialization in a fresh process.
3. Medium, high confidence in code path, effect pending test. StylesheetRegistry snapshot cleanup scans a list per inline entry and deletes files by path. Try identical inline arrivals and replaced paths during rendering. Preserve later arrivals and measure the cost of draining a batch.
4. Measure character indexing on UTF-8 sheets, repeated scans, selector allocations, nesting hoist, inline registration and rendering. Change one primary series per trial. Use a local step ladder only.

## Effects

The [scoping specs](../../spec/style_capsule/scoping_properties_spec.rb) failed on mixed lists, statement boundaries, literal text, hoisting and both size guards. The second pass added a failing case for a style closer formed by comment removal. Check the rewritten CSS as well as the input. A later pass caught whitespace drift and an unnecessary prefix on an existing compound scope. The final product covers 361 ordered pairs plus named boundary cases. This is a bounded grammar, not a proof over arbitrary CSS.

The [cache checks](../../spec/style_capsule/inline_cache_properties_spec.rb) exercise 16 key and admission histories, controlled expiry, mutable strings and a standalone subprocess. Both adapters reproduced stale output. The first cache pass had seven failures. A later omitted-TTL read revived expired CSS. Two failing cases justified enforcing the stored deadline regardless of the read options. The existing nil-TTL tests disagreed. Follow the zero-duration interpretation and document it in the README. A Proc returning false bypasses lookup and storage.

The [transition checks](../../spec/style_capsule/registry_transitions_spec.rb) compare tags and pending state over 1,000 three-step prefixes with three final drains. Both callback cases lost replacements before the fix. Successful head rendering consumes only the original batch. A failed render retains it. Inline registration appends until a clear or a drain, so the first entry identifies the original prefix. Eager files persist.

The browser check on Chrome for Testing 159.0.8154.6 rejected the baseline with 31 mismatches among 52 fixtures. The working tree passed all 52. This compares computed outlines on a local document. No interactive UI changed. Other browser engines and user interfaces were outside scope.

The review followed component CSS through both processors, request state and inline cache to head output. Scope IDs identify components in this fixture. No person data, remote services, database, queue, worker, learned model or device was involved. Instrumentation with external subscribers, unrelated file delivery, concurrency under real application traffic, soak and spike behavior were outside the run.

### Pressure episode

Stopped at 09:56 UTC after eleven trials and an independent passing gate. Further optimization is deferred. [Replay guide](../../spec/README.md#local-pressure-checks) and [limits](../../benchmarks/pressure_limits.json) apply to this local machine class. Process lifetime RSS includes fixtures and runtime. In-memory fixture and cache disk growth was zero by construction. Network is not_in_scope. CPU time is the energy proxy.

Calibration returned p95 values of 11, 22, 33 and 44 microseconds. The direct baseline had patch 1006, simple 790, nest 282 and head 63 microseconds, wall 8.304 ms and CPU 8.275 ms. The raw series below use one warmup, ten batches and alternating order per sample. No production speedup is inferred. Trial 1 through 5 used the initial 1.15 proposal. Trials 6 through 11 used the stricter initial medians. A failed gate kept the episode open. The cache repair between trials 5 and 6 was verified separately. Head timing uses uncached registrations.

1. Remove only snapshot identities in linear time. head_p95_us median 361. 3 passing (regcmd). Gate passed.
2. Scan patch boundaries by byte offset and preserve literals. patch_p95_us median 1897. 4 passing (lexcmd). Gate failed on simple_p95_us. Continue.
3. Join simple branches and handle compound selectors separately. simple_p95_us median 1107. 1 passing (branchcmd). Gate passed.
4. Share the forward boundary scan with nesting. nest_p95_us median 841. 3 passing (nestonly). Gate passed.
5. Check size before a blank predicate without a trimmed copy. allocations median 146349. 59 passing (csscmd). Gate passed.
6. Drop the drained prefix instead of indexing its entries. head_p95_us median 320. 4 passing (regcmd). Gate passed.
7. Append validated tags into one buffer for both paths. allocations median 142489. 72 passing (headcmd). Gate failed on simple_p95_us. Continue.
8. Substitute separators directly. Later rejected for whitespace drift. simple_p95_us median 1500. 59 passing (csscmd). Gate passed.
9. Restrict literal substitution to tight lists. Correctness recovered. simple_p95_us median 2354. 3 passing (tightcmd). Gate failed on simple_p95_us. Continue.
10. Use one character class for the simple-list test. simple_p95_us median 1199. 3 passing (tightcmd). Gate passed.
11. Recognize existing scopes during tokenization and skip allocating literal matches. allocations median 109849. 61 passing (csscmd). Gate passed.

The independent seven-sample gate rejected the archived library on patch_p95_us, nest_p95_us, head_p95_us, wall_ms, cpu_ms, allocations. It accepted the working tree. At load 192, batch wall medians were 249.181 and 25.884 ms. Keep the tighter original RSS limit. Keep the original simple-selector median because the faster proposal was below the variation seen in trials 10 and 11. The other limits use the seven-sample proposal. The reference is local. Compare on matching hardware, with the same Ruby and dependency versions.

### Replay and checks

Set BROWSER to the headless Chrome executable. Use a fresh scratch directory for the baseline export. Trial numbers describe intermediate working trees. The final script replays both endpoints. The comparison below uses the same probe against both libraries. The commands for the old browser and gate are expected to exit 1.

```sh
mkdir -p tmp/properties-base/benchmarks tmp/properties-base/usr/scripts
git archive 0afdab0 lib | tar -xf - -C tmp/properties-base
cp benchmarks/pressure.rb tmp/properties-base/benchmarks/
cp usr/scripts/check_scoping.rb tmp/properties-base/usr/scripts/
ruby tmp/properties-base/benchmarks/pressure.rb --self-test
ruby benchmarks/pressure.rb --self-test
ruby tmp/properties-base/benchmarks/pressure.rb --measure 48
SAMPLES=5 ruby tmp/properties-base/benchmarks/pressure.rb --propose 192 > tmp/pressure-base.json
ruby benchmarks/pressure.rb --gate 192 tmp/pressure-base.json
ruby -rjson -e 'report = JSON.parse(File.read("tmp/pressure-base.json")); report["limits"] = report["median"]; File.write("tmp/pressure-tight.json", JSON.generate(report))'
ruby benchmarks/pressure.rb --gate 192 tmp/pressure-tight.json
SAMPLES=5 ruby tmp/properties-base/benchmarks/pressure.rb --measure 192
ruby benchmarks/pressure.rb --measure 48
SAMPLES=7 ruby benchmarks/pressure.rb --propose 192 > tmp/pressure-end.json
SAMPLES=7 ruby benchmarks/pressure.rb --gate 192 tmp/pressure-tight.json
SAMPLES=7 ruby benchmarks/pressure.rb --gate 192 benchmarks/pressure_limits.json
SAMPLES=7 ruby tmp/properties-base/benchmarks/pressure.rb --gate 192 benchmarks/pressure_limits.json
bundle exec ruby tmp/properties-base/usr/scripts/check_scoping.rb
bundle exec ruby usr/scripts/check_scoping.rb
```

The first small and base rows came from running ruby benchmarks/pressure.rb --measure 48 and SAMPLES=5 ruby benchmarks/pressure.rb --propose 192 on the initial library before trial 1. The end proposal was reviewed before writing limits. The command below records the selection for this run only.

```sh
ruby -rjson -e 'limits = JSON.parse(File.read("tmp/pressure-tight.json")).fetch("limits"); proposal = JSON.parse(File.read("tmp/pressure-end.json")).fetch("limits"); %w[patch_p95_us nest_p95_us head_p95_us wall_ms cpu_ms allocations].each { |key| limits[key] = proposal.fetch(key) }; puts JSON.pretty_generate({load: 192, limits: limits})' > benchmarks/pressure_limits.json
```

The following focused commands identify each trial. The property and integration run passed 47 examples. The last direct suite passed 536 examples with zero failures. Polyrun finished five workers successfully and measured 1,225 of 1,265 executable lines. RBS and the changed-file lint passed. Repository lint reported four pre-existing indentation offenses in the already modified usr/lib/release_version_check.rb, outside this work.

```sh
# regcmd
bundle exec rspec spec/style_capsule/registry_transitions_spec.rb --format progress
# lexcmd
bundle exec rspec spec/style_capsule/scoping_properties_spec.rb -e 'following statements' -e 'quoted content' -e 'style closer' -e 'step suppression' --format progress
# branchcmd
bundle exec rspec spec/style_capsule/scoping_properties_spec.rb -e 'each branch' --format progress
# nestonly
bundle exec rspec spec/style_capsule/scoping_properties_spec.rb spec/style_capsule/css_processor_spec.rb -e 'hoist' --format progress
# csscmd
bundle exec rspec spec/style_capsule/scoping_properties_spec.rb spec/style_capsule/css_processor_spec.rb --format progress
# headcmd
bundle exec rspec spec/style_capsule/registry_transitions_spec.rb spec/style_capsule/stylesheet_registry_spec.rb spec/style_capsule/head_injection_middleware_spec.rb --format progress
# tightcmd
bundle exec rspec spec/style_capsule/scoping_properties_spec.rb spec/style_capsule/css_processor_spec.rb --format progress -e 'whitespace around' -e 'each branch' -e 'multiple selectors'
bundle exec rspec spec/style_capsule/inline_cache_properties_spec.rb spec/style_capsule/stylesheet_registry*_spec.rb spec/integration --format progress
bundle exec rspec spec/style_capsule/{scoping_properties,inline_cache_properties,registry_transitions}_spec.rb spec/integration --format progress
POLYRUN_COVERAGE=1 bundle exec polyrun parallel-rspec --workers 5 --merge-failures
bundle exec polyrun report-coverage -i coverage/merged.json
bundle exec rspec --format progress
bundle exec rbs validate
bundle exec rubocop lib/style_capsule/css_processor.rb lib/style_capsule/css_scanner.rb lib/style_capsule/stylesheet_registry.rb spec/style_capsule/{inline_cache_properties,scoping_properties,registry_transitions,stylesheet_registry,stylesheet_registry_standalone}_spec.rb spec/integration/{phlex,view_component}_integration_spec.rb benchmarks/pressure.rb usr/scripts/check_scoping.rb --format simple --cache false
bundle exec rubocop --cache false --format simple
git diff --check -- README.md lib spec
```

### Package size

The gem includes docs, including this evidence. A build from 0afdab0 was 58,880 bytes. The working tree build measured 70,144 bytes. These local packages were not published.

```sh
mkdir -p tmp/properties-gem
git archive 0afdab0 | tar -xf - -C tmp/properties-gem
(cd tmp/properties-gem && gem build style_capsule.gemspec --output ../properties-original.gem)
wc -c tmp/properties-original.gem
gem build style_capsule.gemspec --output tmp/pressure-after.gem && wc -c tmp/properties-original.gem tmp/pressure-after.gem
```

### Raw samples

```csv
run,load,patch_p95_us,simple_p95_us,nest_p95_us,head_p95_us,wall_ms,cpu_ms,allocations,peak_bytes
small,48,1489,1168,1074,256,27.567,27.405,148089,26804224
small,48,1432,659,1676,316,28.565,28.42,148089,26918912
small,48,2200,621,961,256,27.971,27.775,148089,26820608
base,192,13507,1809,7305,2994,248.269,246.889,591169,27705344
base,192,13674,1807,7662,3092,254.257,252.726,591169,27164672
base,192,14254,1886,7777,2965,256.166,254.163,591169,27754496
base,192,13827,1785,7845,3031,257.515,254.31,591169,27852800
base,192,15478,2320,11177,4510,277.117,262.723,591169,27869184
1,192,16853,2827,8880,419,231.632,227.426,591179,27721728
1,192,14567,2024,7361,329,223.678,221.843,591179,27279360
1,192,14384,1765,7997,361,231.563,230.079,591179,27803648
2,192,1897,2174,8230,486,103.157,102.661,269189,26984448
2,192,1098,2760,7923,347,99.823,99.373,269189,27426816
2,192,1925,1411,8968,400,101.116,100.569,269189,27262976
3,192,2121,1107,7567,353,97.619,97.088,242319,26918912
3,192,1162,1172,7649,309,96.634,96.32,242319,27459584
3,192,1356,1074,7507,321,96.68,96.254,242319,26918912
4,192,2641,1229,841,422,31.392,30.861,146379,26984448
4,192,1701,1940,738,525,30.642,29.824,146379,27295744
4,192,2785,1065,1050,384,30.389,30.13,146379,27017216
5,192,2284,1816,666,313,30.78,30.405,146349,26951680
5,192,1320,2156,849,622,29.831,29.608,146349,26869760
5,192,2661,1070,911,321,29.882,29.737,146349,26673152
6,192,2678,1219,590,320,29.371,29.281,146329,26640384
6,192,1399,2141,650,328,29.719,29.537,146329,26738688
6,192,2539,1240,625,271,29.255,29.143,146329,26591232
7,192,1727,1875,646,247,29.214,28.985,142489,26984448
7,192,1757,2253,805,907,31.124,30.091,142489,26951680
7,192,1802,1554,500,276,29.619,29.316,142489,27344896
8,192,1765,1911,1408,289,28.478,28.321,113689,26869760
8,192,1929,1500,923,343,29.776,29.156,113689,27230208
8,192,2260,908,721,540,27.915,27.404,113689,26968064
9,192,2547,2504,520,284,33.662,31.275,113689,27082752
9,192,1987,1461,611,401,29.426,28.958,113689,26705920
9,192,1807,2354,519,361,28.742,28.498,113689,27066368
10,192,1855,1199,1572,295,28.138,27.996,113689,27017216
10,192,2246,1285,576,264,26.273,26.222,113689,26607616
10,192,2527,841,638,283,26.227,26.176,113689,27131904
11,192,2080,1121,756,257,27.728,27.504,109849,27017216
11,192,2080,1275,549,294,27.046,26.942,109849,26558464
11,192,2158,1203,651,310,26.861,26.749,109849,26918912
recheck,192,13376,1958,7601,2810,246.868,246.034,591169,27443200
recheck,192,34872,2271,20911,11724,348.717,263.424,591169,27328512
recheck,192,16656,4371,7549,3602,259.449,245.56,591169,27738112
recheck,192,15465,1953,8856,2934,256.637,248.002,591169,27459584
recheck,192,15732,2337,7923,3225,263.297,254.274,591169,27557888
end48,48,936,963,223,159,9.513,9.212,27769,27017216
end48,48,1013,347,1018,176,9.457,9.358,27769,26656768
end48,48,916,1608,208,158,9.887,9.204,27769,26918912
end,192,2142,882,675,256,27.648,27.112,109849,27131904
end,192,1798,1245,544,355,27.571,27.003,109849,26853376
end,192,2160,869,972,296,27.361,26.728,109849,27148288
end,192,2252,1342,542,254,27.25,26.842,109849,26918912
end,192,2274,896,582,379,26.39,26.16,109849,27049984
end,192,1929,1663,1067,279,27.904,26.949,109849,26918912
end,192,2058,938,718,322,26.049,25.993,109849,27148288
confirm,192,2063,851,633,283,25.594,25.481,109849,26984448
confirm,192,1664,1079,540,317,25.584,25.491,109849,26771456
confirm,192,1593,771,639,241,25.269,25.071,109849,27492352
confirm,192,1779,1040,547,260,25.719,25.613,109849,26673152
confirm,192,1929,820,575,276,25.505,25.401,109849,27115520
confirm,192,1745,1175,540,245,25.846,25.772,109849,26705920
confirm,192,2035,1038,640,374,26.277,26.102,109849,26918912
green,192,1978,827,768,275,25.884,25.857,109849,26673152
green,192,1684,1176,522,251,25.64,25.604,109849,27017216
green,192,1875,907,828,275,26.224,26.16,109849,27049984
green,192,1761,1162,499,277,25.557,25.524,109849,26951680
green,192,2258,975,719,265,25.977,25.939,109849,26771456
green,192,1783,1190,476,280,26.047,25.98,109849,26656768
green,192,2091,876,628,334,25.414,25.318,109849,27049984
reject,192,13894,1655,7557,2925,249.785,248.248,591169,27787264
reject,192,13823,1869,7456,2936,249.181,247.692,591169,27328512
reject,192,13608,1747,7441,3010,248.36,247.549,591169,27688960
reject,192,13558,1712,7325,3038,248.552,247.698,591169,27377664
reject,192,14085,1657,7586,2857,249.82,248.308,591169,27508736
reject,192,12946,1741,7397,2975,243.514,242.656,591169,27508736
reject,192,13886,1893,7775,2989,250.7,249.129,591169,27607040
```

## Source

- [Scoping](../../rfcs/0003-attribute-scoping.md)
- [Registry](../../rfcs/0005-stylesheet-registry.md)
- [Caching](../../rfcs/0006-cache-and-file-writer.md)
