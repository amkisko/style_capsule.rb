# frozen_string_literal: true

require "strscan"

module StyleCapsule
  # Byte offsets keep Rack and captured markup consistent even across multibyte text.
  # @api private
  module MarkupScanner
    TOKEN = %r{<!--|</head\s*>|<(body|script|style|title|textarea)(?=[\s/>])|<[a-z!][^<>"']*+["']}i
    TAG_END = /(?:[^>"']++|"[^"]*"|'[^']*')*>/
    RAW_END = %w[script style title textarea].to_h { |name| [name, %r{</#{name}\s*>}i] }.freeze

    # A body opener rules out a later head. Nil can also mean an incomplete prefix.
    def self.head_boundary(html, &unfinished_text)
      scan(html, head: true, &unfinished_text)
    end

    def self.extract_styles(html)
      output = +""
      segments = []
      cursor = 0
      scan(html, head: false) do |opening, content, closing, after|
        output << html.byteslice(cursor...opening)
        segments << html.byteslice(content...closing)
        cursor = after
      end
      return [html, nil] if segments.empty?

      output << html.byteslice(cursor..)
      [output.strip, segments.join("\n\n")]
    end

    def self.scan(html, head:, &block)
      scanner = StringScanner.new(html)
      while scanner.skip_until(TOKEN)
        opening = scanner.pos - scanner.matched_size
        if closing_head?(html, opening)
          return opening if head
        elsif (tag = element_name(scanner))
          return false if head && tag == "body"
          return unless scan_element(scanner, tag, opening, head, &block)
        else
          return unless skip_literal(scanner)
        end
      end
      nil
    end

    def self.closing_head?(html, opening)
      html.getbyte(opening + 1) == "/".ord
    end

    def self.element_name(scanner)
      tag = scanner[1]
      tag&.downcase!(:ascii)
      tag
    end

    def self.scan_element(scanner, tag, opening, head)
      return unless scanner.skip(TAG_END)
      return true if tag == "body"

      content = scanner.pos
      ending = RAW_END[tag]
      return unless ending
      unless scanner.skip_until(ending)
        yield content if head && block_given?
        return
      end

      yield opening, content, scanner.pos - scanner.matched_size, scanner.pos if !head && tag == "style"
      true
    end

    def self.skip_literal(scanner)
      return scanner.skip_until(/-->/) if scanner.matched == "<!--"

      scanner.pos -= 1
      scanner.skip(TAG_END)
    end
    private_class_method :closing_head?, :element_name, :scan, :scan_element, :skip_literal
  end
end
