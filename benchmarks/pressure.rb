# frozen_string_literal: true

require "json"
require "open3"
require "active_support"
require_relative "../lib/style_capsule"

module Pressure
  SCENARIO = case ENV["SCENARIO"]
  when "delivery"
    require_relative "delivery"
    Delivery
  when "responses"
    require_relative "responses"
    Responses
  when nil
    nil
  else
    raise "unknown scenario"
  end

  module_function

  def peak_bytes
    if RUBY_PLATFORM.include?("linux")
      return Integer(File.read("/proc/self/status")[/^VmHWM:\s+(\d+)/, 1]) * 1024
    end

    raise "Unsupported peak RSS meter" unless RUBY_PLATFORM.include?("darwin") && 0.size == 8

    darwin_peak_bytes
  end

  def darwin_peak_bytes
    require "fiddle"
    # Darwin LP64 rusage starts with two timevals followed by ru_maxrss in bytes.
    usage = "\0" * 256
    read_usage = Fiddle::Function.new(Fiddle::Handle::DEFAULT["getrusage"],
      [Fiddle::TYPE_INT, Fiddle::TYPE_VOIDP], Fiddle::TYPE_INT)
    raise "getrusage failed" unless read_usage.call(0, usage).zero?

    usage.unpack1("@32q")
  end

  def workloads(size)
    return SCENARIO.new(size).workloads if SCENARIO

    processor = StyleCapsule::CssProcessor
    registry = StyleCapsule::StylesheetRegistry
    css = ('.café, .b, :is(.x,.y) { content: "a,b"; color:red }' + "\n") * size
    simple = (".a,.b,.c,.d,.e,.f,.g,.h{color:red}\n" * size)
    rows = Array.new(size) { |i| ".item#{i}{color:red}" }
    {
      patch: -> { processor.scope_selectors(css, "bench") },
      simple: -> { processor.scope_selectors(simple, "bench") },
      nest: -> { processor.scope_with_nesting(css, "bench") },
      head: lambda {
        rows.each { |row| registry.register_inline(row) }
        registry.render_head_stylesheets
      }
    }
  end

  def percentiles(times)
    times.transform_values { |values| values.sort[(values.size * 0.95).ceil - 1] }
      .transform_keys { |name| "#{name}_p95_us" }
  end

  # rubocop:disable Metrics/AbcSize -- keep counter reads adjacent to the timed batch
  def measure(size, reverse)
    stages = workloads(size).to_a
    stages.reverse! if reverse
    stages.each { |_, work| work.call }
    times = Hash.new { |hash, key| hash[key] = [] }
    allocations = GC.stat(:total_allocated_objects)
    cpu = Process.clock_gettime(Process::CLOCK_PROCESS_CPUTIME_ID)
    wall = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    10.times do
      stages.each do |name, work|
        start = Process.clock_gettime(Process::CLOCK_MONOTONIC, :microsecond)
        work.call
        times[name] << Process.clock_gettime(Process::CLOCK_MONOTONIC, :microsecond) - start
      end
    end
    elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - wall
    used = Process.clock_gettime(Process::CLOCK_PROCESS_CPUTIME_ID) - cpu
    count = GC.stat(:total_allocated_objects) - allocations
    percentiles(times).merge("wall_ms" => (elapsed * 1000).round(3),
      "cpu_ms" => (used * 1000).round(3), "allocations" => count, "peak_bytes" => peak_bytes)
  end

  # rubocop:enable Metrics/AbcSize

  def calibrate
    fixture = SCENARIO ? SCENARIO::CALIBRATION : {patch: 11, simple: 22, nest: 33, head: 44}
    actual = percentiles(fixture.transform_values { |n| [n + 1] + [n] * 19 })
    expected = fixture.to_h { |stage, value| ["#{stage}_p95_us", value] }
    raise "p95 mixup" unless actual == expected

    result = measure(16, false)
    validate_meters(result, expected.keys)
    SCENARIO&.validate_outputs
    {fixture: actual, direct: result}
  end

  def validate_meters(result, stages)
    raise "aggregate mixup" unless result["wall_ms"] * 1000 >= result.values_at(*stages).sum
    raise "invalid meter" unless result.values.all?(&:positive?)
  end

  def samples(size)
    count = Integer(ENV.fetch("SAMPLES", "3"))
    raise "use an odd sample count of at least three" unless count >= 3 && count.odd?

    Array.new(count) do |index|
      output, status = Open3.capture2(RbConfig.ruby, __FILE__, "--sample", size.to_s, index.to_s)
      raise "sample failed" unless status.success?

      JSON.parse(output)
    end
  end

  def run(mode, size, path)
    return calibrate if mode == "--self-test"
    raise "use --sample, --measure, --propose or --gate" unless %w[--sample --measure --propose --gate].include?(mode)

    load = Integer(size)
    raise "load must be positive" unless load.positive?
    return measure(load, Integer(path).odd?) if mode == "--sample"

    summarize(mode, load, path)
  end

  def median_series(rows)
    rows.first.keys.to_h { |key| [key, rows.map { |row| row.fetch(key) }.sort[rows.size / 2]] }
  end

  def summarize(mode, load, path)
    rows = samples(load)
    medians = median_series(rows)
    report = {load: load, samples: rows, median: medians}
    case mode
    when "--propose"
      report[:limits] = medians.transform_values { |value| (value * 1.15).ceil }
    when "--gate"
      report[:failed] = failures(JSON.parse(File.read(path)), load, medians)
    end
    report
  end

  def failures(baseline, load, medians)
    raise "load mismatch" unless baseline.fetch("load") == load

    limits = baseline.fetch("limits")
    raise "series mismatch" unless limits.keys.sort == medians.keys.sort

    medians.keys.select { |key| medians[key] > limits.fetch(key) }
  end
end

if $PROGRAM_NAME == __FILE__
  result = Pressure.run(*ARGV.values_at(0, 1, 2))
  $stdout.puts JSON.generate(result)
  exit 1 if result[:failed]&.any?
end
