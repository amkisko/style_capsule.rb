# frozen_string_literal: true

require "style_capsule/head_injection_middleware"

RSpec.describe StyleCapsule::HeadInjectionMiddleware do
  let(:registry) { StyleCapsule::StylesheetRegistry }
  let(:chunks) { ["<head>", "</head><body>ää</body>"] }
  let(:headers) { {"content-type" => "text/html", "transfer-encoding" => "chunked", "etag" => "old", "last-modified" => "Mon, 01 Jan 2024 00:00:00 GMT"}.freeze }

  before { registry.clear }
  after { registry.clear }

  def deliver(fields, body: chunks, status: 200, method: "GET")
    app = lambda do |_|
      registry.register_inline(".late{}")
      [status, fields, body]
    end
    described_class.new(app).call("REQUEST_METHOD" => method)
  end

  it "rewrites ordinary lowercase Rack fields without stale representation metadata" do
    _, fields, result = deliver(headers)
    expect(result.join).to include(".late{}")
    expect(fields).to eq("content-type" => "text/html", "content-length" => result.join.bytesize.to_s)
  end

  it "does not mutate the source chunks or the public injection input" do
    original = +"<head></head>"
    _, _, output = deliver(headers, body: [original])
    registry.register_inline(".late{}")
    expect(registry.inject_pending_head_stylesheets(original)).to eq(output.join)
    expect(original).to eq("<head></head>")
  end

  it "can inject inline styles without constructing a Rails view" do
    controller = double("controller")
    app = lambda do |_|
      registry.register_inline(".inline{}")
      [200, headers, chunks]
    end
    _, _, output = described_class.new(app).call("action_controller.instance" => controller)
    expect(output.join).to include(".inline{}")
  end

  it "uses the controller asset helper for a mix of inline CSS and files" do
    view = double("view")
    allow(view).to receive(:stylesheet_link_tag).with("theme").and_return('<link href="/theme-1.css">')
    app = lambda do |_|
      registry.register_inline(".inline{}")
      registry.register("theme")
      [200, headers, chunks]
    end
    env = {"action_controller.instance" => double("controller", view_context: view)}
    _, _, output = described_class.new(app).call(env)
    expect(output.join).to include("/theme-1.css", ".inline{}")
  end

  it "reads one buffer and does not enumerate or close a converted body twice" do
    body = Class.new do
      def initialize(chunks)
        @chunks = chunks
      end

      def each(&block)
        raise "already closed" if @closed

        @chunks.each(&block)
      end

      def to_ary
        close
        @chunks
      end

      def close
        raise "second close" if @closed

        @closed = true
      end
    end
    [chunks, ["fragment"], [""], []].each do |parts|
      _, _, response = deliver({"Content-Type" => "text/html"}, body: body.new(parts))
      output = response.each.to_a.join
      expect(output).to eq((parts == chunks) ? "<head><style type=\"text/css\">.late{}</style>\n</head><body>ää</body>" : parts.join)
      expect(registry.pending_head_stylesheets?).to be(false)
    end
  end

  it "retains styles when converting the response ends the request context" do
    body = Object.new
    body.define_singleton_method(:to_ary) do
      StyleCapsule::StylesheetRegistry.clear
      ["<head></head>"]
    end
    _, _, output = deliver(headers, body: body)
    expect(output.join).to include(".late{}")
    expect(registry.pending_head_stylesheets?).to be(false)
  end

  it "leaves excluded representations untouched and does not leak their styles into the next reply" do
    [
      [{"Content-Type" => ["text/html", "application/json"]}, {}],
      [{"Content-Encoding" => "gzip"}, {}], [{"Content-Type" => "text/htmlish"}, {}],
      [{"Cache-Control" => "private, no-transform"}, {}], [{"Content-Range" => "bytes 0-5/10"}, {}],
      [{}, {status: 206}], [{}, {status: 204}], [{}, {status: 205}], [{}, {method: "HEAD"}],
      [{}, {status: 404}]
    ].each do |extra, options|
      fields = {"Content-Type" => "text/html"}.merge(extra)
      _, returned, body = deliver(fields, **options)
      expect(returned).to eq(fields)
      expect(body).to equal(chunks)
      expect(registry.pending_head_stylesheets?).to be(false), [extra, options].inspect
    end
  end

  it "releases pending request state on exceptions and preserves eager registrations" do
    registry.register_eager("common")
    app = lambda do |_|
      registry.register_inline(".stale{}")
      raise "interrupted"
    end
    expect { described_class.new(app).call({}) }.to raise_error("interrupted")
    expect(registry.pending_head_stylesheets?).to be(false)
    expect(registry.render_head_stylesheets).to include("common")
  ensure
    registry.clear_manifest
  end

  it "does not confuse comments, quoted attributes or body text with the head terminator" do
    html = '<head><meta content="</head>"><style>x{content:"</head>"}</style></head>'
    _, _, output = deliver(headers, body: [html])
    expect(output.join).to eq(html.sub(%r{</head>\z}, "<style type=\"text/css\">.late{}</style>\n</head>"))
    fragment = '<body><script>let end = "</head>"</script></body>'
    _, _, untouched = deliver(headers, body: [fragment])
    expect(untouched.join).to eq(fragment)
  end

  it "inserts UTF-8 CSS into binary Rack chunks at every byte split" do
    html = "<head><title>Ää</title></head>".b
    expected = "<head><title>Ää</title><style type=\"text/css\">.hää{}</style>\n</head>".b
    (0..html.bytesize).each do |split|
      app = lambda do |_|
        registry.register_inline(".hää{}")
        [200, headers, [html.byteslice(0, split), html.byteslice(split..)]]
      end
      _, fields, result = described_class.new(app).call({})
      expect(result.join).to eq(expected)
      expect(fields["content-length"]).to eq(expected.bytesize.to_s)
    end
  end

  it "only inserts tags at the actual head boundary, independent of chunking" do
    prefix = '<head><!-- </head> --><script>let s = "</head>"</script><title></head></title>'
    suffix = "</HEAD  ><body></body>"
    html = prefix + suffix
    (0..html.length).each do |split|
      _, _, response = deliver({"Content-Type" => "text/html"}, body: [html[...split], html[split..]])
      expect(response.join).to eq(%(#{prefix}<style type="text/css">.late{}</style>\n#{suffix})), split.to_s
    end
  end
end
