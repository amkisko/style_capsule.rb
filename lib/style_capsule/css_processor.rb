# frozen_string_literal: true

require_relative "instrumentation"
require_relative "css_scanner"

module StyleCapsule
  # Shared CSS processing logic for scoping selectors with attribute selectors
  #
  # Supports two scoping strategies:
  # 1. Selector patching (default): Adds [data-capsule="..."] prefix to each selector
  #    - Wider browser support (all modern browsers)
  #    - Requires CSS parsing and transformation
  # 2. CSS nesting (optional): Wraps style rules in [data-capsule="..."] { ... }
  #    - Avoids per-selector rewrite
  #    - Requires CSS nesting support (Chrome 112+, Firefox 117+, Safari 16.5+)
  #    - Hoists non-nestable at-rules (@keyframes, @font-face, @import, ...) to top level
  # rubocop:disable Metrics/ModuleLength -- processor owns patching, nesting hoist, and validation
  module CssProcessor
    # Maximum CSS content size (1MB) to prevent DoS attacks
    MAX_CSS_SIZE = 1_000_000

    CAPSULE_ID_PATTERN = /\A[a-zA-Z0-9_-]+\z/

    STYLE_ELEMENT_BREAKOUT_PATTERN = %r{</style}i

    # At-rules whose inner selectors must not receive attribute scoping
    NON_SCOPING_AT_RULES = %w[keyframes font-face property].freeze

    # At-rules that must stay at the top level under CSS nesting
    HOISTABLE_AT_RULES = %w[
      keyframes font-face import charset namespace property
    ].freeze

    # Rewrite CSS selectors to include attribute-based scoping
    #
    # Transforms:
    #   .section { color: red; }
    #   .heading:hover { opacity: 0.8; }
    #
    # Into:
    #   [data-capsule="a1b2c3d4"] .section { color: red; }
    #   [data-capsule="a1b2c3d4"] .heading:hover { opacity: 0.8; }
    #
    # Uses attribute selectors instead of renaming classes, so styles apply only
    # within scoped components. Leaves @keyframes / @font-face / @property steps alone.
    #
    # @param css_string [String] Original CSS content
    # @param capsule_id [String] The capsule ID to use in attribute selector
    # @param component_class [Class, String, nil] Optional component class for instrumentation
    # @return [String] CSS with scoped selectors
    # @raise [ArgumentError] If CSS content exceeds maximum size or capsule_id is invalid
    def self.scope_selectors(css_string, capsule_id, component_class: nil)
      return css_string unless processable?(css_string, capsule_id)

      Instrumentation.instrument_css_processing(
        strategy: :selector_patching,
        component_class: component_class || "Unknown",
        capsule_id: capsule_id,
        css_content: css_string
      ) do
        capsule_attr = %([data-capsule="#{capsule_id}"])
        result = patch_selectors(CssScanner.without_comments(css_string), capsule_attr)
        reject_style_element_breakout!(result)
        result
      end
    end

    # Scope CSS using CSS nesting (wraps nestable rules in [data-capsule] { ... })
    #
    # Avoids per-selector rewrite. Requires CSS nesting support in browsers
    # (Chrome 112+, Firefox 117+, Safari 16.5+). Non-nestable at-rules are written
    # before the wrapper so @keyframes and @font-face stay valid.
    #
    # Transforms:
    #   .section { color: red; }
    #   .heading:hover { opacity: 0.8; }
    #
    # Into:
    #   [data-capsule="a1b2c3d4"] {
    #     .section { color: red; }
    #     .heading:hover { opacity: 0.8; }
    #   }
    #
    # @param css_string [String] Original CSS content
    # @param capsule_id [String] The capsule ID to use in attribute selector
    # @param component_class [Class, String, nil] Optional component class for instrumentation
    # @return [String] CSS with nesting wrapper and hoisted at-rules
    # @raise [ArgumentError] If CSS content exceeds maximum size or capsule_id is invalid
    # rubocop:disable Metrics/AbcSize -- size check, breakout, instrument, then hoist and wrap
    def self.scope_with_nesting(css_string, capsule_id, component_class: nil)
      return css_string unless processable?(css_string, capsule_id)

      Instrumentation.instrument_css_processing(
        strategy: :nesting,
        component_class: component_class || "Unknown",
        capsule_id: capsule_id,
        css_content: css_string
      ) do
        capsule_attr = %([data-capsule="#{capsule_id}"])
        hoisted, nestable = hoist_top_level_at_rules(css_string)
        nest_stripped = nestable.strip
        if nest_stripped.empty?
          hoisted
        elsif hoisted.empty?
          "#{capsule_attr} {\n#{nest_stripped}\n}"
        else
          "#{hoisted}\n#{capsule_attr} {\n#{nest_stripped}\n}"
        end
      end
    end
    # rubocop:enable Metrics/AbcSize

    def self.processable?(css, capsule_id)
      return false if css.nil?
      if css.bytesize > MAX_CSS_SIZE
        raise ArgumentError, "CSS content exceeds maximum size of #{MAX_CSS_SIZE} bytes (got #{css.bytesize} bytes)"
      end
      return false unless css.match?(/[^\s\0]/)

      reject_style_element_breakout!(css)
      validate_capsule_id!(capsule_id)
      true
    end

    # Reject CSS that would close an enclosing HTML style element
    #
    # HTML parses style-element content until the first case-insensitive closer,
    # including sequences inside CSS comments or string literals.
    #
    # @param css_string [String, nil] CSS that will be placed inside a style tag
    # @raise [ArgumentError] If the string contains a style element closer
    def self.reject_style_element_breakout!(css_string)
      # Core path must not call ActiveSupport String#blank?
      # rubocop:disable Rails/Blank -- standalone hosts may lack ActiveSupport
      return if css_string.nil? || css_string.empty?
      # rubocop:enable Rails/Blank
      return unless css_string.match?(STYLE_ELEMENT_BREAKOUT_PATTERN)

      raise ArgumentError, "CSS content must not contain a style element closer"
    end

    # Validate capsule ID to prevent injection attacks
    #
    # @param capsule_id [String] Capsule ID to validate
    # @raise [ArgumentError] If capsule_id is invalid
    def self.validate_capsule_id!(capsule_id)
      unless capsule_id.is_a?(String)
        raise ArgumentError, "capsule_id must be a String (got #{capsule_id.class})"
      end

      if capsule_id.empty?
        raise ArgumentError, "capsule_id cannot be empty"
      end

      if capsule_id.length > 100
        raise ArgumentError, "Invalid capsule_id: too long (max 100 characters, got #{capsule_id.length})"
      end

      unless capsule_id.match?(CAPSULE_ID_PATTERN)
        raise ArgumentError, "Invalid capsule_id: must contain only alphanumeric characters, hyphens, and underscores (got: #{capsule_id.inspect})"
      end
    end

    def self.patch_selectors(css, attribute)
      output = +""
      depth = 0
      suppressed = nil
      CssScanner.each_part(css, CssScanner::RULE) do |part, token|
        if token == "{"
          depth += 1
          unless suppressed
            name = part[/\A\s*@([a-zA-Z-]+)/, 1]
            suppressed = depth if name && NON_SCOPING_AT_RULES.include?(name.downcase)
            part = patch_list(part, attribute) unless name
          end
        elsif token == "}"
          suppressed = nil if depth == suppressed
          depth -= 1
        end
        output << part << token
      end
      output
    end

    def self.patch_list(part, attribute)
      body = part.strip
      return part if body.empty?

      unless body.match?(/[:\[\\("'\s]/)
        return part.sub(body) { "#{attribute} " + body.gsub(",", ", #{attribute} ") }
      end

      branches = []
      CssScanner.each_part(body, CssScanner::LIST) do |branch, _, scoped|
        selector = branch.strip
        branches << (scoped ? selector : patch_branch(selector, attribute))
      end
      part.sub(body) { branches.join(", ") }
    end

    def self.patch_branch(selector, attribute)
      return selector if selector.empty?
      return "#{attribute} #{selector}" unless selector.start_with?(":host")

      selector.sub(/\A:host-context\(([^)]+)\)/, "#{attribute} \\1")
        .sub(/\A:host\(([^)]+)\)/, "#{attribute}\\1")
        .sub(/\A:host\b/, attribute)
    end

    def self.hoist_top_level_at_rules(css)
      hoisted = []
      nestable = +"" if css.include?("@")
      rule = +""
      depth = 0
      CssScanner.each_part(css, CssScanner::RULE) do |part, token|
        depth += 1 if token == "{"
        depth -= 1 if token == "}"
        raise ArgumentError, "Unexpected closing CSS brace" if depth.negative?
        next unless nestable

        rule << part << token
        next unless depth.zero? && !rule.empty?

        name = CssScanner.without_comments(rule)[/\A\s*@([a-zA-Z-]+)/, 1]
        if name && HOISTABLE_AT_RULES.include?(name.downcase)
          raise ArgumentError, "Unterminated at-rule in CSS" if token.empty?

          hoisted << rule.strip
        else
          nestable << rule
        end
        rule = +""
      end
      raise ArgumentError, "Unterminated CSS block" unless depth.zero?

      [hoisted.join("\n"), nestable || css]
    end

    private_class_method :processable?, :patch_branch, :patch_list, :validate_capsule_id!, :patch_selectors,
      :hoist_top_level_at_rules
  end
  # rubocop:enable Metrics/ModuleLength
end
