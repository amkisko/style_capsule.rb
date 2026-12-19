# frozen_string_literal: true

require "style_capsule/head_injection_middleware"

RSpec.describe StyleCapsule::HeadInjectionMiddleware do
  let(:registry) { StyleCapsule::StylesheetRegistry }
  let(:style) { "<style type=\"text/css\">.hää{}</style>\n" }
  let(:tail) { ("<body>" + "ä" * 100_000).freeze }
  let(:fields) { {"content-type" => "text/html"} }

  before { registry.clear }
  after { registry.clear }

  def inject(chunks)
    app = lambda do |_|
      registry.register_inline(".hää{}")
      [200, fields, chunks]
    end
    _, headers, output = described_class.new(app).call({})
    expect(registry.pending_head_stylesheets?).to be(false)
    check_length(headers, output)
    output
  end

  def check_length(headers, output)
    return if headers.equal?(fields)

    expect(headers["content-length"]).to eq(output.sum(&:bytesize).to_s)
  end

  it "delivers a single large source as segments instead of copying the entire body" do
    html = ("<head></head>" + tail).freeze
    parts = inject([html].freeze)
    expect(parts.size).to be > 1
    expect(parts.join).to eq("<head>#{style}</head>#{tail}")
  end

  it "preserves large trailing chunks at every split of a closing tag" do
    before = "<head><title>Äiti</title>"
    ending = "</HEad \n>"
    (0..ending.bytesize).each do |split|
      chunks = [before, ending.byteslice(0, split), "", ending.byteslice(split..), tail].freeze
      output = inject(chunks)
      expect(output.last).to equal(tail)
      expect(output.join).to eq(before + style + ending + tail)
    end
  end

  it "preserves an end tag split inside a very large chunk after an initial short chunk" do
    before = "<head>" + ("ä" * 11_000)
    closing = "</head>"
    [[before, closing + tail], ["<head>", before.delete_prefix("<head>") + closing + tail]].each do |parts|
      expect(inject(parts).join).to eq(before + style + closing + tail)
    end
  end

  it "finds a late boundary beyond split comments, quoted attributes and raw text" do
    padding = "a" * 17_000
    blocks = ["<head><!--", "<body></head>", padding, "-->", '<meta title="', padding, '</head>">',
      "<script>", padding, "</head>", "</scr", "ipt>", "<style>", padding, "</style>"]
    result = inject([*blocks, "</head>", tail])
    expect(result.join).to eq(blocks.join + style + "</head>" + tail)
  end

  it "retains raw end tags across the prefix and subsequent chunk boundaries" do
    ["script", "title", "style", "textarea"].each do |name|
      opening = "<head><#{name}>"
      closing = "</#{name}>"
      (0..closing.bytesize).each do |split|
        parts = [opening, "x" * 8192, "y" * 8192, "ä" * 20_000, closing.byteslice(0, split), "", closing.byteslice(split..)]
        result = inject([*parts, "</head>", tail])
        expect(result.join).to eq(parts.join + style + "</head>" + tail)
      end
    end
  end

  it "leaves large fragments and misleading closing tags after the body untouched" do
    unfinished = ["<script>", "x" * 8192, "y" * 8192, "more"]
    [["<bo", "dy>", tail, "</head>"], [tail], ["<script>", tail, "</head>"], unfinished, []].each do |parts|
      expect(inject(parts)).to equal(parts)
    end
  end

  it "works in bytes even when separately encoded Rack chunks cannot be joined as text" do
    prefix = "<head><title>Äiti</title>"
    suffix = "</head><body>\xff".b
    result = inject([prefix, suffix])
    expect(result.map(&:b).join).to eq(prefix.b + style.b + suffix)
  end

  it "preserves arbitrary response bytes past a valid closing head" do
    bytes = "<head></head>\xff".dup.force_encoding("UTF-8")
    result = inject([bytes])
    expect(result.map(&:b).join).to eq("<head>".b + style.b + "</head>\xff".b)
  end
end
