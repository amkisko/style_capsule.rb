# frozen_string_literal: true

require_relative "../lib/style_capsule/head_injection_middleware"

class Responses
  CALIBRATION = {single: 17, split: 27, fragment: 37, long_head: 47}.freeze
  HEAD = "<html><head><title>Test</title>"
  TAIL = "</head><body>"
  STYLE = "<style type=\"text/css\">.card{}</style>\n"
  BLOCK = ("x" * 4096).freeze

  def initialize(size)
    blocks = Array.new(size, BLOCK)
    @single = [(HEAD + TAIL + blocks.join).freeze]
    @split = [HEAD, "</he", "ad><body>", *blocks]
    @fragment = ["<body>", *blocks]
    @long_head = [HEAD, "<script>", *blocks, "</script>", TAIL]
    @middleware = StyleCapsule::HeadInjectionMiddleware.new(lambda { |env|
      StyleCapsule::StylesheetRegistry.register_inline(".card{}")
      [200, {"content-type" => "text/html"}, env.fetch("fixture")]
    })
  end

  def workloads
    {single: @single, split: @split, fragment: @fragment, long_head: @long_head}.transform_values do |parts|
      -> { @middleware.call("fixture" => parts) }
    end
  end

  def self.validate_outputs
    [2, 16].each do |size|
      expected = expected_bodies(BLOCK * size)
      new(size).workloads.each do |name, work|
        validate_response(name, work.call, expected.fetch(name))
      end
    end
  end

  def self.expected_bodies(tail)
    html = HEAD + STYLE + TAIL + tail
    {single: html, split: html, fragment: "<body>" + tail,
     long_head: HEAD + "<script>" + tail + "</script>" + STYLE + TAIL}
  end

  def self.validate_response(name, response, expected)
    _, headers, chunks = response
    raise "wrong bytes for #{name}" unless chunks.join == expected
    raise "pending styles after #{name}" if StyleCapsule::StylesheetRegistry.pending_head_stylesheets?
    return if name == :fragment

    raise "wrong length for #{name}" unless headers["content-length"] == expected.bytesize.to_s
  end
end
