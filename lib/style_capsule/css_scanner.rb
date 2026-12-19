# frozen_string_literal: true

require "strscan"

module StyleCapsule
  # StringScanner positions are byte offsets, including on multibyte sheets.
  module CssScanner
    LITERAL = %r{"(?:[^"\\]++|\\.)*+(?:"|\z)|'(?:[^'\\]++|\\.)*+(?:'|\z)|\\.|/\*.*?(?:\*/|\z)}m
    RULE = /#{LITERAL}|[()\[\]{};]/
    LIST = /#{LITERAL}|[()\[\],]/

    def self.without_comments(css)
      return css unless css.include?("/*")

      css.gsub(LITERAL) { |text| text.start_with?("/*") ? "" : text }
    end

    # Keep one cursor for quote, escape and group boundaries in either grammar.
    # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity
    def self.each_part(css, pattern)
      scanner = StringScanner.new(css)
      start = 0
      depth = 0
      scoped = false
      while scanner.skip_until(pattern)
        next unless scanner.matched_size == 1

        token = scanner.matched
        case token
        when "(", "["
          scoped = true if depth.zero? && token == "[" && scanner.match?(/data-capsule=/)
          depth += 1
        when ")", "]"
          depth -= 1 if depth.positive?
        when "{", "}", ";", ","
          next unless depth.zero?

          yield css.byteslice(start, scanner.pos - start - 1), token, scoped
          scoped = false
          start = scanner.pos
        end
      end
      yield css.byteslice(start..), "", scoped
    end
    # rubocop:enable Metrics/AbcSize, Metrics/CyclomaticComplexity
  end
  private_constant :CssScanner
end
