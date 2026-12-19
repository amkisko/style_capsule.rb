# frozen_string_literal: true

require "phlex"
require_relative "../lib/style_capsule/head_injection_middleware"

class Delivery
  REGISTRY = StyleCapsule::StylesheetRegistry
  CALIBRATION = {component: 15, manifest: 25, pending: 35, rack: 45}.freeze

  class Card < Phlex::HTML
    include StyleCapsule::Component

    style_capsule head_rendering: true

    def component_styles
      ".card { display: flex }"
    end

    def view_template
      div(class: "card") { "Card" }
    end
  end

  def self.validate_outputs
    REGISTRY.clear_manifest
    probe = new(2)
    probe.validate_rendering
    raise "missing pending checks" unless probe.pending == 2
    raise "pending styles after clear" if REGISTRY.pending_head_stylesheets?
    raise "missing Rack injection" unless probe.rack.last.join.include?(".card{}</style>\n</head>")
  end

  def validate_rendering
    raise "missing components" unless component.scan("display: flex").size == 2

    links = manifest.scan(%r{/assets/assets/style-(\d+)\.css}).flatten
    raise "missing manifest entries" unless links == %w[0 1 1]
  end

  def initialize(size)
    @paths = Array.new(size) { |index| "assets/style-#{index}" }
    @paths.each { |path| REGISTRY.register_eager(path, namespace: :base) }
    @middleware = StyleCapsule::HeadInjectionMiddleware.new(lambda { |_env|
      REGISTRY.register_inline(".card{}")
      [200, {"Content-Type" => "text/html"}, ["<html><head>", "</head>", "<body>Card</body></html>"]]
    })
  end

  def workloads
    CALIBRATION.keys.to_h { |name| [name, method(name)] }
  end

  def component
    @paths.size.times { Card.new.call }
    REGISTRY.render_head_stylesheets(namespace: :default)
  end

  def manifest
    @paths.each_with_index { |path, i| REGISTRY.register(path, namespace: i.even? ? :base : :other) }
    REGISTRY.render_head_stylesheets
  end

  def pending
    @paths.each { |path| REGISTRY.register(path) }
    @paths.size.times { raise "lost pending files" unless REGISTRY.pending_head_stylesheets? }
  ensure
    REGISTRY.clear
  end

  def rack
    result = nil
    @paths.size.times { result = @middleware.call({}) }
    result
  end
end
