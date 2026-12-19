# frozen_string_literal: true

RSpec.describe StyleCapsule::CssProcessor do
  let(:attribute) { '[data-capsule="x"]' }

  it "accepts a brace word for nesting only when all prefixes and the final balance are valid" do
    (1..6).each do |length|
      ["{", "}"].repeated_permutation(length) do |tokens|
        word = tokens.join
        reduced = word.dup
        reduced.gsub!("{}", "") while reduced.include?("{}")
        ["", "@import 'a.css';"].each do |prefix|
          input = prefix + word
          if reduced.empty?
            expect(described_class.scope_with_nesting(input, "x")).to include(word)
          else
            expect { described_class.scope_with_nesting(input, "x") }.to raise_error(ArgumentError), input
          end
        end
      end
    end
  end

  def patch(css)
    described_class.scope_selectors(css, "x")
  end

  it "scopes each branch independently and is stable on a second pass" do
    selectors = [".a", ".b", '[title="a,b"]', ":is(.a, .b)", ":not(:where(.a,.b))",
      ".a\\,b", "[title='[data-capsule=x]']", ':not([data-capsule="y"])', ".hää"]
    branches = selectors.flat_map { |s| [[s, "#{attribute} #{s}"], ["#{attribute} #{s}", "#{attribute} #{s}"]] }
    branches << [":host(.open)", "#{attribute}.open"]
    branches.product(branches).each do |pair|
      input, expected = pair.transpose.map { |list| "#{list.join(", ")} { color: red }" }
      result = patch(input)
      expect(result).to eq(expected), input
      expect(patch(result)).to eq(result), input
    end
  end

  it "preserves the first rewrite for whitespace around list separators" do
    [".a , .b", ".a\t,\n.b", ".a,.b"].each do |selectors|
      first = patch("#{selectors} {}")
      expect(patch(first)).to eq(first)
    end
  end

  it "leaves existing top-level scopes intact without trusting nested mentions" do
    existing = '.tag[data-capsule="y"]'
    expect(patch("#{existing}, .b{}")).to eq("#{existing}, #{attribute} .b{}")
  end

  it "scopes rules following statements, including semicolons in strings" do
    ["@layer base;", '@import "a;b.css";', '@import url("a;b.css");'].each do |statement|
      expect(patch("#{statement} .b{}")).to eq("#{statement} #{attribute} .b{}")
    end
  end

  it "preserves quoted content and escapes while removing real comments" do
    ['"a/*b*/c"', '"a\\"{;}b"', "'}'", '"{"', '"/*"'].each do |value|
      rule = ".a { content: #{value}; }"
      expect(patch("/* .x{} */#{rule}.b{}")).to eq("#{attribute} #{rule}#{attribute} .b{}")
    end
  end

  it "preserves quoted braces, comments and semicolons while hoisting" do
    import = '@import "a;b.css";'
    frames = "@keyframes spin { to { opacity: 1 } }"
    rule = '.a { content: "{" }'
    result = described_class.scope_with_nesting("#{import}/* } */#{rule}#{frames}", "x")
    expect(result).to eq("#{import}\n#{frames}\n#{attribute} {\n/* } */#{rule}\n}")
  end

  it "hoists complete rules without adding an empty wrapper and rejects incomplete blocks" do
    frames = "@keyframes spin { to { opacity: 1 } }"
    expect(described_class.scope_with_nesting(frames, "x")).to eq(frames)
    [frames.delete_suffix("}"), '@import "a.css"'].each do |incomplete|
      expect { described_class.scope_with_nesting(incomplete, "x") }.to raise_error(ArgumentError, /Unterminated/)
    end
  end

  it "rejects a style closer produced by removing a comment" do
    expect { patch(".a { --text: </sty/**/le> }") }.to raise_error(ArgumentError, /style element closer/)
  end

  it "keeps step suppression local to the keyframes block" do
    frames = "@keyframes fade { from {opacity:0} to {opacity:1} }"
    expect(patch("@media print {#{frames}.a{}}.b{}")).to eq("@media print {#{frames}#{attribute} .a{}}#{attribute} .b{}")
  end

  %i[scope_selectors scope_with_nesting].each do |method|
    it "enforces the byte boundary including blank strings for #{method}" do
      limit = described_class::MAX_CSS_SIZE
      [" " * limit, "ä" * (limit / 2)].each do |css|
        expect { described_class.public_send(method, css + " ", "x") }.to raise_error(ArgumentError, /maximum size/)
        expect { described_class.public_send(method, css, "x") }.not_to raise_error
      end
    end
  end
end
