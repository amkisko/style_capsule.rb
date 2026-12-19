# frozen_string_literal: true

require "open3"

RSpec.describe StyleCapsule::StylesheetRegistry do
  let(:clock) { Time.utc(2026, 1, 1) }

  before do
    described_class.clear
    described_class.clear_inline_cache
    allow(described_class).to receive(:current_time).and_return(clock)
  end

  after do
    described_class.clear
    described_class.clear_inline_cache
  end

  def render(css, namespace: :main, capsule_id: "x", key: "shared", &policy)
    described_class.register_inline(css, cache_key: key, namespace: namespace, capsule_id: capsule_id,
      cache_strategy: :proc, cache_proc: policy)
    described_class.render_head_stylesheets
  end

  it "matches a cold render after any distinct-key or refused first render" do
    keys = %w[red blue]
    keys.product(keys, [true, false], [true, false]).each do |first, second, admit, reuse|
      described_class.clear_inline_cache
      cold = render(".second{}") { [second, reuse, nil] }
      described_class.clear_inline_cache
      prior = render(".first{}") { [first, admit, nil] }
      warm = render(".second{}") { [second, reuse, nil] }
      expected = (first == second && admit && reuse) ? prior : cold
      expect(warm).to eq(expected), [first, second, admit, reuse].inspect
    end
  end

  it "partitions reusable CSS by component key, namespace, capsule and Proc key" do
    policy = ->(*) { ["a", true, nil] }
    render(".red{}", &policy)
    expect(render(".blue{}") { ["b", true, nil] }).to include(".blue{}")
    expect(render(".blue{}", namespace: :other, &policy)).to include(".blue{}")
    expect(render(".blue{}", capsule_id: "y", &policy)).to include(".blue{}")
    expect(render(".blue{}", key: "other", &policy)).to include(".blue{}")
    expect(render(".blue{}", &policy)).to include(".red{}")
    described_class.clear_inline_cache("shared")
    expect(render(".blue{}", &policy)).to include(".blue{}")
  end

  it "bypasses reads and writes for refused CSS" do
    render(".red{}") { ["a", false, nil] }
    expect(render(".blue{}") { ["a", true, nil] }).to include(".blue{}")
    expect(render(".green{}") { ["a", false, nil] }).to include(".green{}")
    expect(render(".red{}") { ["a", true, nil] }).to include(".blue{}")
  end

  it "checks the stored deadline before reuse even between cleanup passes" do
    policy = ->(*) { ["a", true, described_class.current_time + 10] }
    render(".red{}", &policy)
    allow(described_class).to receive(:current_time).and_return(clock + 9)
    expect(render(".blue{}", &policy)).to include(".red{}")
    allow(described_class).to receive(:current_time).and_return(clock + 10)
    expect(render(".blue{}", &policy)).to include(".blue{}")
  end

  it "keeps the first value until the time cache deadline" do
    options = {cache_strategy: :time, cache_ttl: 10, cache_key: "time"}
    described_class.register_inline(".red{}", **options)
    described_class.render_head_stylesheets
    allow(described_class).to receive(:current_time).and_return(clock + 9)
    described_class.register_inline(".blue{}", **options)
    expect(described_class.render_head_stylesheets).to include(".red{}")
    allow(described_class).to receive(:current_time).and_return(clock + 10)
    described_class.register_inline(".blue{}", **options)
    expect(described_class.render_head_stylesheets).to include(".blue{}")
  end

  it "cannot revive expired time entries by omitting the TTL on read" do
    described_class.cache_inline_css("time", ".old{}", cache_strategy: :time, cache_ttl: 5)
    expect(described_class.cached_inline("time", cache_strategy: :time)).to eq(".old{}")
    allow(described_class).to receive(:current_time).and_return(clock + 6)
    expect(described_class.cached_inline("time", cache_strategy: :time)).to be_nil
  end

  it "keeps a snapshot of a caller's mutable key and CSS" do
    key = +"first"
    css = +".red{}"
    render(css) { [key, true, nil] }
    key.replace("second")
    css.replace(".blue{}")
    expect(render(".green{}") { ["first", true, nil] }).to include(".red{}")
  end

  it "renders cached CSS without preloading ActiveSupport" do
    script = <<~RUBY
      registry = StyleCapsule::StylesheetRegistry
      registry.register_inline(".a{}", cache_strategy: :time, cache_key: "a", cache_ttl: 60)
      puts registry.render_head_stylesheets
    RUBY
    output, status = Open3.capture2e(RbConfig.ruby, "-Ilib", "-rstyle_capsule", "-e", script)
    expect(status.success?).to be(true), output
    expect(output).to include(".a{}")
  end
end
