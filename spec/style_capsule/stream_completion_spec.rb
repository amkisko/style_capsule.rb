# frozen_string_literal: true

require "style_capsule/head_injection_middleware"

RSpec.describe StyleCapsule::HeadInjectionMiddleware do
  let(:registry) { StyleCapsule::StylesheetRegistry }
  let(:env) { {"rack.response_finished" => []} }
  let(:headers) { {"content-type" => "text/html"} }

  before { registry.clear }

  after do
    registry.clear
    registry.clear_manifest
  end

  def respond_with(body, fields = headers, &register)
    app = lambda do |_|
      register&.call
      [200, fields, body]
    end
    described_class.new(app).call(env)
  end

  def finish(error = nil)
    env.fetch("rack.response_finished").reverse_each { |callback| callback.call(env, 200, headers, error) }
  end

  it "keeps pending files until the server finishes an unconsumed stream" do
    registry.register_eager("shared")
    stream = Object.new
    stream.define_singleton_method(:each) { raise "not yet" }
    _, _, output = respond_with(stream) do
      registry.register("user")
      registry.register_inline(".private{}")
    end
    expect(output).to equal(stream)
    expect(registry.pending_head_stylesheets?).to be(true)
    finish(IOError.new("disconnected"))
    expect(registry.pending_head_stylesheets?).to be(false)
    expect(registry.render_head_stylesheets).to eq('<link rel="stylesheet" href="/assets/shared.css">')
  end

  it "releases late registrations from the streaming call before the next request" do
    stream = lambda do |io|
      registry.register_inline(".late{}")
      io << "part"
    end
    _, _, output = respond_with(stream)
    expect(output.call(+"")).to eq("part")
    finish
    _, _, reply = respond_with(["<head></head>"]) { registry.register_inline(".new{}") }
    expect(reply.join).to include(".new{}")
    expect(reply.join).not_to include(".late{}")
  end

  it "does not clear replacement state if completion runs late" do
    respond_with(->(_) {}) { registry.register_inline(".first{}") }
    registry.clear
    registry.register_inline(".second{}")
    finish
    expect(registry.render_head_stylesheets).to include(".second{}")
  end

  it "finishes the originating Fiber without clearing the callback Fiber" do
    previous = StyleCapsule.isolation_level
    StyleCapsule.isolation_level = :fiber
    owner = Fiber.new do
      respond_with(->(_) {}) { registry.register("first") }
      Fiber.yield
      registry.pending_head_stylesheets?
    end
    owner.resume
    registry.register_inline(".sibling{}")
    finish
    expect(registry.render_head_stylesheets).to include(".sibling{}")
    expect(owner.resume).to be(false)
  ensure
    registry.clear
    StyleCapsule.isolation_level = previous
  end

  it "does not retain styles for an excluded stream without a finish callback" do
    env.clear
    stream = ->(_) {}
    _, _, result = respond_with(stream, {"content-type" => "text/event-stream"}) { registry.register("event") }
    expect(result).to equal(stream)
    expect(registry.pending_head_stylesheets?).to be(false)
  end

  it "does not consume a body owned by a partial hijack" do
    fields = headers.merge("rack.hijack" => ->(_) {})
    chunks = ["<head></head>"]
    _, returned, output = respond_with(chunks, fields) { registry.register_inline(".unused{}") }
    expect(returned).to equal(fields)
    expect(output).to equal(chunks)
    expect(registry.pending_head_stylesheets?).to be(false)
  end

  it "closes the original body if building the view fails before conversion" do
    body = double("body", to_ary: [], close: nil)
    controller = double("controller")
    allow(controller).to receive(:view_context).and_raise("view failed")
    env["action_controller.instance"] = controller
    expect { respond_with(body) { registry.register("card") } }.to raise_error("view failed")
    expect(body).to have_received(:close).once
    expect(registry.pending_head_stylesheets?).to be(false)
  end
end
