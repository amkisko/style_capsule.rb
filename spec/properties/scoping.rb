# frozen_string_literal: true

require "polyrun/property"
require_relative "../../lib/style_capsule/css_processor"

property = Polyrun::Property
selector = property.elements([".card", ".hää", ".a\\,b", ':not([data-capsule="y"])', '[title="a,b"]', ":is(.x, .y)"])
branches = property.array(of: property.tuple(selector, property.boolean), min: 1, max: 12)
capsule = property.text(alphabet: "abc012_-", min: 1, max: 100)

property.check(:selector_lists, input: property.tuple(capsule, branches),
  examples: [["a" * 100, [[".card", true], [".hää", false]]]]) do |(id, list), check|
  attribute = %([data-capsule="#{id}"])
  input = list.map { |name, scoped| scoped ? "#{attribute} #{name}" : name }
  expected = list.map { |name, _| "#{attribute} #{name}" }
  frames = "@keyframes spin {from{opacity:0}to{opacity:1}}"
  sheet = "@media screen {#{frames}#{input.join(", ")}{}}.after{}"
  result = StyleCapsule::CssProcessor.scope_selectors(sheet, id)

  check.assert(:scoped, result == "@media screen {#{frames}#{expected.join(", ")}{}}#{attribute} .after{}")
  check.assert(:idempotent, StyleCapsule::CssProcessor.scope_selectors(result, id) == result)
end
