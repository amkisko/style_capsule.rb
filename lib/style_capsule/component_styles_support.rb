# frozen_string_literal: true

module StyleCapsule
  # Shared module for component styles support (used by both Component and ViewComponent)
  #
  # Provides unified support for both instance and class method component_styles:
  # - Instance method: `def component_styles` - dynamic rendering, supports all cache strategies except :file
  # - Class method: `def self.component_styles` - static rendering, supports all cache strategies including :file
  module ComponentStylesSupport
    # @return [String] The per-instance copy of the component's capsule ID.
    def component_capsule
      @component_capsule ||= (self.class.custom_capsule_id || self.class.default_capsule_id).dup
    end

    # Check if component defines styles (instance or class method)
    #
    # @return [Boolean]
    def component_styles?
      !resolve_component_styles.nil?
    end

    # Resolve component styles (from instance or class method)
    #
    # @return [String, nil] CSS content or nil if no styles defined
    def component_styles_content
      resolve_component_styles&.first
    end

    # Check if component uses class method styles exclusively (required for file caching)
    #
    # Returns true only if class styles are defined and instance styles are not.
    #
    # @return [Boolean]
    def class_styles_only?
      resolve_component_styles&.last == :class
    end

    # Check if file caching is allowed for this component
    #
    # File caching is only allowed for class method component_styles
    #
    # @return [Boolean]
    def file_caching_allowed?
      cache_strategy = self.class.inline_cache_strategy
      return false unless cache_strategy == :file
      class_styles_only?
    end

    private

    def scope_css(css_content)
      capsule_id = component_capsule
      strategy = self.class.css_scoping_strategy
      fingerprint = Digest::SHA1.hexdigest(css_content.to_s)
      self.class.fetch_css_cache("#{self.class.name}:#{capsule_id}:#{strategy}:#{fingerprint}") do
        if strategy == :nesting
          CssProcessor.scope_with_nesting(css_content, capsule_id, component_class: self.class)
        else
          CssProcessor.scope_selectors(css_content, capsule_id, component_class: self.class)
        end
      end
    end

    def warn_file_cache_fallback(component_class)
      return if component_class.instance_variable_get(:@_style_capsule_file_cache_warned)

      component_class.instance_variable_set(:@_style_capsule_file_cache_warned, true)
      label = component_class.name
      # Class#name can be nil/empty for anonymous classes; avoid ActiveSupport blank?
      # rubocop:disable Rails/Blank -- standalone hosts may lack ActiveSupport
      label = component_class.inspect if label.nil? || label.empty?
      # rubocop:enable Rails/Blank
      warn "[StyleCapsule] :file cache strategy requires class-method component_styles; " \
           "falling back to :none for #{label}"
    end

    def class_styles_content
      self.class.component_styles
    rescue NoMethodError
      nil
    end

    def resolve_component_styles
      if respond_to?(:component_styles, true)
        css = component_styles
        return [css, :instance] if css && /[^\s\0]/.match?(css.to_s)
      end

      return unless self.class.respond_to?(:component_styles)

      css = class_styles_content
      [css, :class] if css && /[^\s\0]/.match?(css.to_s)
    end
  end
end
