# frozen_string_literal: true

require "json"
require "open3"
require "tempfile"
require_relative "../../lib/style_capsule/css_processor"

prefix = '[data-capsule="x"] '
branches = [".a", ".b", '[title="a,b"]', ":is(.a, .b)", ":not(.a,.b)", ':not([data-capsule="y"])']
scoped = branches.to_h { |branch| [branch, prefix + branch] }
scoped[prefix + ".a"] = prefix + ".a"
cases = scoped.keys.product(scoped.keys).to_h do |pair|
  [pair.join(", "), scoped.values_at(*pair).join(", ")]
end
cases['[title="a,b"]'] = prefix + '[title="a,b"]'
cases["@layer base; .b"] = "@layer base; #{prefix}.b"
cases[":is(.a, .b)"] = prefix + ":is(.a, .b)"

rows = cases.map do |selector, scoped_selector|
  declaration = " { outline-style: solid }"
  input = selector + declaration
  reference = scoped_selector + declaration
  if selector == ":is(.a, .b)"
    input += " .b { outline-style: none }"
    reference += " #{prefix}.b { outline-style: none }"
  end
  [reference, StyleCapsule::CssProcessor.scope_selectors(input, "x")]
end

html = <<~HTML
  <!doctype html><meta charset="UTF-8"><style></style>
  <div data-capsule="x"><i class="a" id="a"></i><i class="b" id="b" title="a,b"></i><i id="c"></i></div>
  <i class="b" id="outside" title="a,b"></i><pre></pre>
  <script>
    function read(css) {
      document.querySelector("style").textContent = css
      return [...document.querySelectorAll("i")].filter(node =>
        getComputedStyle(node).outlineStyle === "solid").map(node => node.id)
    }
    const rows = #{JSON.generate(rows)}
    const report = rows.map(([reference, actual]) => [read(reference), read(actual)])
    document.querySelector("pre").textContent = JSON.stringify(report)
  </script>
HTML

Tempfile.create(["scoping", ".html"]) do |file|
  file.write(html)
  file.close
  output, status = Open3.capture2(ENV.fetch("BROWSER", "chromium"), "--headless", "--disable-background-networking",
    "--dump-dom", "file://#{file.path}")
  abort "Browser failed" unless status.success?
  report = JSON.parse(output[%r{<pre>(.*?)</pre>}m, 1] || "[]")
  abort "Incomplete browser report" unless report.size == cases.size && report.first == [%w[a], %w[a]]

  failures = cases.keys.zip(report).reject { |_, (expected, actual)| expected == actual }
  failures.each { |selector, (expected, actual)| warn "#{selector} expected #{expected.inspect}, got #{actual.inspect}" }
  puts "#{report.size} cases, #{failures.size} mismatches"
  exit 1 if failures.any?
end
