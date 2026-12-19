# frozen_string_literal: true

RSpec.describe StyleCapsule::StylesheetRegistry do
  let(:registry) { described_class }

  after do
    registry.clear
    registry.clear_manifest
  end

  def apply(action, namespace)
    case action
    when :boot then registry.register_eager("shared", namespace: namespace, media: "print")
    when :register then registry.register("shared", namespace: namespace, media: "screen")
    when :inline then registry.register_inline(".#{namespace}{}", namespace: namespace)
    when :clear then registry.clear(namespace: namespace)
    when :render then return registry.render_head_stylesheets(namespace: namespace)
    end
    nil
  end

  def model_tags(eager, pending, namespace)
    media = if pending.include?(:register)
      "screen"
    elsif eager
      "print"
    end
    tags = []
    tags << %(<link rel="stylesheet" href="/assets/shared.css" media="#{media}">) if media
    pending.count(:inline).times { tags << %(<style type="text/css">.#{namespace}{}</style>) }
    tags.join("\n")
  end

  def expected_trace(steps)
    eager = {}
    pending = {}
    steps.map do |action, namespace|
      case action
      when :boot then eager[namespace] = true
      when :register, :inline then (pending[namespace] ||= []) << action
      when :clear then pending.delete(namespace)
      end
      tags = model_tags(eager[namespace], pending.delete(namespace) || [], namespace) if action == :render
      [tags, !pending.empty?]
    end
  end

  it "agrees with the file overlay and ordered inline model after every transition" do
    actions = %i[boot register inline render clear].product(%i[admin user])
    actions.repeated_permutation(3) do |prefix|
      registry.clear
      registry.clear_manifest
      steps = prefix + [[:render, :admin], [:render, :user], [:render, :admin]]
      actual = steps.map { |step| [apply(*step), registry.pending_head_stylesheets?] }
      expect(actual).to eq(expected_trace(steps)), steps.inspect
    end
  end

  it "treats string and symbol namespace variants alike, including blank keys" do
    ["", " \t", "\0", " padded ", "user"].each do |name|
      registry.register("card", namespace: name.to_sym)
      namespace = name.strip.empty? ? :default : name
      expect(registry.render_head_stylesheets(namespace: namespace)).to include("card.css")
      expect(registry.pending_head_stylesheets?).to be(false)
    end
  end

  it "isolates eager paths from a view helper that appends the extension in place" do
    registry.clear_manifest
    registry.clear
    registry.register_eager("card")
    context = double("view")
    allow(context).to receive(:stylesheet_link_tag) { |path| path << ".css" }
    expect(registry.render_head_stylesheets(context)).to eq("card.css")
    expect(registry.render_head_stylesheets).to include('href="/assets/card.css"')
  end

  it "keeps eager order across namespaces while request options replace individual paths" do
    registry.clear_manifest
    registry.clear
    registry.register_eager("shared", namespace: :first, media: "print")
    registry.register_eager("shared", namespace: :second, media: "screen")
    registry.register("late", namespace: :first)
    registry.register("shared", namespace: :first, media: "all")
    expect(registry.render_head_stylesheets).to eq(<<~HTML.chomp)
      <link rel="stylesheet" href="/assets/shared.css" media="all">
      <link rel="stylesheet" href="/assets/shared.css" media="screen">
      <link rel="stylesheet" href="/assets/late.css">
    HTML
    expect(registry.render_head_stylesheets).to include('media="print"', 'media="screen"')
  end

  it "does not consume identical arrivals after a callback clears and replaces the batch" do
    registry.clear
    registry.clear_manifest
    registry.register("old")
    registry.register_inline(".a{}")
    context = double("view")
    allow(context).to receive(:stylesheet_link_tag) do
      registry.clear
      registry.register_inline(".a{}")
      "old"
    end
    expect(registry.render_head_stylesheets(context)).to include("old", ".a{}")
    expect(registry.render_head_stylesheets).to include(".a{}")
  end

  [nil, :admin].each do |target|
    it "keeps same-path replacements and identical CSS arriving during render of #{target || "all namespaces"}" do
      context = double("view")
      registry.clear
      registry.clear_manifest
      registry.register("shared", namespace: :admin, media: "screen")
      registry.register_inline(".a{}", namespace: :admin)
      allow(context).to receive(:stylesheet_link_tag) do |_, media:|
        registry.register("shared", namespace: :admin, media: "print")
        registry.register_inline(".a{}", namespace: :admin)
        media
      end
      expect(registry.render_head_stylesheets(context, namespace: target)).to start_with("screen")
      expect(registry.render_head_stylesheets).to include('media="print"', ".a{}")
      expect(registry.pending_head_stylesheets?).to be(false)
    end
  end
end
