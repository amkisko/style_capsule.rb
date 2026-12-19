# frozen_string_literal: true

require_relative "markup_scanner"

module StyleCapsule
  # Bounded per-execution-scope cache for scoped CSS from ERB / standalone helpers
  # (avoids unbounded Thread/Fiber store growth).
  module HelperScopeCache
    MAX_SCOPE_CACHE_ENTRIES = 256

    private

    # @param full_html [String]
    # @return [Array(String, String, nil)] html_without_styles, combined_css (nil if none)
    def extract_styles_from_markup(full_html)
      MarkupScanner.extract_styles(full_html)
    end

    def scope_css_with_bounded_cache(css_content, capsule_id)
      fingerprint = Digest::SHA1.hexdigest(css_content.to_s)
      cache_key = "style_capsule_#{capsule_id}_#{fingerprint}"

      cache = ExecutionState[ExecutionState::SCOPE_CACHE_KEY] ||= {}
      cached = cache[cache_key]
      return cached.dup if cached

      scoped_css = CssProcessor.scope_selectors(css_content, capsule_id)
      store_scoped_css(cache, cache_key, scoped_css)
      scoped_css
    end

    def store_scoped_css(cache, key, css)
      cache.shift if cache.size >= MAX_SCOPE_CACHE_ENTRIES && !cache.key?(key)
      cache[key] = css.dup.freeze
    end
  end
end
