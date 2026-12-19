# frozen_string_literal: true

require "open3"

RSpec.describe StyleCapsule::ComponentClassMethods do
  let(:component) do
    Class.new(Phlex::HTML) do
      include StyleCapsule::Component

      capsule_id "indigo"

      def component_styles
        ".x{color:indigo}"
      end

      def view_template
        span { "sample" }
      end
    end
  end

  it "isolates configured IDs from caller and instance changes" do
    configured = +"custom"
    component.capsule_id(configured)
    configured.replace("changed")
    expect(component.new.component_capsule).to eq("custom")
    component.new.component_capsule.replace("mutated")
    expect(component.new.component_capsule).to eq("custom")
  end

  it "uses the assigned class name after an anonymous component becomes named" do
    klass = Class.new(Phlex::HTML) { include StyleCapsule::Component }
    anonymous = klass.new.component_capsule
    stub_const("NamedCard", klass)
    expected = "a#{Digest::SHA1.hexdigest("NamedCard")[0, 7]}"
    expect(klass.new.component_capsule).to eq(expected)
    expect(anonymous).not_to eq(expected)
    klass.new.component_capsule.replace("mutated")
    expect(klass.new.component_capsule).to eq(expected)
  end

  it "counts distinct cache keys when a fill is repeated at capacity" do
    limit = described_class::MAX_CSS_CACHE_ENTRIES
    limit.times { |index| component.store_css_cache(index.to_s, ".x{}") }
    component.store_css_cache("1", ".new{}")
    expect(component.css_cache.size).to eq(limit)
    expect(component.css_cache.fetch("0")).to eq(".x{}")
    expect(component.css_cache.fetch("1")).to eq(".new{}")
  end

  it "does not refill a cleared cache from an earlier render" do
    ready = Queue.new
    resume = Queue.new
    callback = lambda do |*args|
      next unless args.last[:capsule_id] == "indigo"

      ready << true
      resume.pop(timeout: 5)
    end
    ActiveSupport::Notifications.subscribed(callback, "style_capsule.css_processor.scope") do
      worker = Thread.new { component.new.call } # rubocop:disable ThreadSafety/NewThread -- hold a render across a cache clear
      begin
        expect(ready.pop(timeout: 5)).to be(true)
        component.clear_css_cache
      ensure
        resume << true
        worker.join
      end
      expect(worker.value).to include("color:indigo")
      expect(component.css_cache).to be_empty
    end
  end

  it "clears class and shared inline CSS when the development reloader prepares" do
    script = <<~RUBY
      class ReloadedCard
        include StyleCapsule::Component
      end
      registry = StyleCapsule::StylesheetRegistry
      registry.cache_inline_css("card", ".stale{}", cache_strategy: :time, cache_ttl: 60)
      ReloadedCard.store_css_cache("card", ".stale{}")
      StyleCapsule::Railtie.config.to_prepare_blocks.each(&:call)
      abort "stale class CSS" unless ReloadedCard.css_cache.empty?
      abort "stale inline CSS" if registry.cached_inline("card", cache_strategy: :time)
    RUBY
    output, status = Open3.capture2e({"RAILS_ENV" => "development"}, RbConfig.ruby,
      "-Ilib", "-rrails", "-rstyle_capsule", "-e", script)
    expect(status.success?).to be(true), output
  end
end
