# frozen_string_literal: true

require_relative "pressure"
require_relative "../lib/style_capsule/head_injection_middleware"

class Soak
  REGISTRY = StyleCapsule::StylesheetRegistry
  HEADERS = {"content-type" => "text/html"}.freeze
  HTML = ["<head>", "</head><body></body>"].freeze
  BATCH = 10_000

  def initialize
    @middleware = StyleCapsule::HeadInjectionMiddleware.new(method(:application))
    REGISTRY.register_eager("shared")
  end

  def run(batches)
    batches.times do |batch|
      BATCH.times { |index| request(batch * BATCH + index) }
      checkpoint((batch + 1) * BATCH)
    end
    check_recovery
  end

  private

  def check_recovery
    REGISTRY.clear_inline_cache
    raise "cache did not clear" unless REGISTRY.inline_cache.empty?

    request(0)
    raise "cache did not refill" unless REGISTRY.inline_cache.size == 1
    puts JSON.generate(recovered: true)
  end

  def application(env)
    index = env.fetch("index")
    css = ".item#{index}{}"
    REGISTRY.register_inline(css, cache_key: index.to_s, cache_strategy: :time, cache_ttl: 3600)
    case index % 5
    when 1 then [200, HEADERS, ->(io) { io << "part" }]
    when 2 then [200, HEADERS, ->(_) { raise "cancelled stream was consumed" }]
    when 3 then [204, {}, []]
    when 4 then raise IOError, "interrupted"
    else [200, HEADERS, HTML]
    end
  end

  def request(index)
    env = {"index" => index, "rack.response_finished" => []}
    status, headers, body = @middleware.call(env)
    error = consume(body, index)
  rescue IOError => error
    raise unless index % 5 == 4
  ensure
    env["rack.response_finished"].reverse_each { |callback| callback.call(env, status, headers, error) }
    raise "pending styles after request #{index}" if REGISTRY.pending_head_stylesheets?
  end

  def consume(body, index)
    case index % 5
    when 0 then check_html(body, index)
    when 1 then body.call(+"")
    when 2 then return IOError.new("cancelled")
    when 4 then raise "missing application error"
    end
    nil
  end

  def check_html(body, index)
    expected = "<head><style type=\"text/css\">.item#{index}{}</style>\n</head><body></body>"
    raise "wrong output at #{index}" unless body.join == expected
  end

  def checkpoint(count)
    entries = REGISTRY.inline_cache.size
    raise "unexpected cache size" unless entries == REGISTRY::MAX_INLINE_CACHE_ENTRIES
    raise "lost eager registration" unless REGISTRY.render_head_stylesheets.include?("shared.css")

    GC.start
    report_usage(count, entries)
  end

  def report_usage(count, entries)
    live = GC.stat(:heap_live_slots)
    puts JSON.generate(requests: count, entries: entries, live_slots: live, peak_bytes: Pressure.peak_bytes)
    @warmed_slots = live if count == 2 * BATCH
    return if count < 5 * BATCH

    # Allow one additional live slot per 100 requests after two warmup batches.
    growth = live - @warmed_slots
    raise "retained #{growth} extra live slots after #{count} requests" if growth * 100 > count - 2 * BATCH
  end
end

batches = Integer(ARGV.fetch(0, "10"))
raise "use a positive batch count" unless batches.positive?

Soak.new.run(batches)
