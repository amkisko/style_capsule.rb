# frozen_string_literal: true

require "polyrun/property"
require_relative "../../lib/style_capsule"

property = Polyrun::Property
namespaces = %w[admin user]
namespace = property.elements(namespaces)
path = property.elements(%w[card theme fonts])
invalid = property.elements(["", "/absolute", "a/../b", "bad>name"])

observe = lambda do |registry|
  files = namespaces.to_h do |name|
    [name, registry.stylesheets_for(namespace: name).map { |entry| entry.fetch(:file_path) }]
  end
  [files, registry.pending_head_stylesheets?]
end

property.machine(:registry, initial: -> { namespaces.to_h { |name| [name, []] } },
  subject: -> { StyleCapsule::StylesheetRegistry }, observe: observe,
  cleanup: ->(registry) { registry.clear }) do |machine|
  machine.command(:register, args: property.tuple(namespace, path), weight: 3,
    predict: ->(model, (name, file)) { [model.merge(name => model.fetch(name) | [file]), nil] },
    apply: lambda { |registry, (name, file)|
      registry.register(file, namespace: name)
      nil
    })

  machine.command(:reject_path, args: property.tuple(namespace, invalid), reject: true,
    predict: ->(model, _) { [model, :rejected] },
    apply: lambda do |registry, (name, file)|
      registry.register(file, namespace: name)
      :accepted
    rescue ArgumentError
      :rejected
    end)

  machine.command(:clear, args: namespace,
    predict: ->(model, name) { [model.merge(name => []), nil] },
    apply: lambda { |registry, name|
      registry.clear(namespace: name)
      nil
    })

  machine.command(:render, args: namespace,
    predict: lambda { |model, name|
      tags = model.fetch(name).map { |file| %(<link rel="stylesheet" href="/assets/#{file}.css">) }
      [model.merge(name => []), tags.join("\n")]
    },
    apply: ->(registry, name) { registry.render_head_stylesheets(namespace: name) })

  machine.invariant(:ordered_files) { |model, (files, _)| files == model }
  machine.invariant(:pending) { |model, (_, pending)| pending == model.values.any?(&:any?) }
end
