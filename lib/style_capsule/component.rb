# frozen_string_literal: true

require "digest/sha1"
require_relative "component_class_methods"
# ActiveSupport string extensions are conditionally required in lib/style_capsule.rb

module StyleCapsule
  # Phlex component concern for encapsulated CSS
  #
  # This implements attribute-based CSS scoping for component encapsulation:
  # - CSS selectors are rewritten to include [data-capsule="..."] attribute selectors
  # - Class names remain unchanged (no renaming)
  # - Scope ID is per-component-type (shared across all instances)
  # - Styles are rendered as <style> tag in body before component HTML
  # - Automatically wraps component content in a scoped wrapper element
  #
  # Usage in a Phlex component:
  #
  # Instance method (dynamic rendering, all cache strategies except :file):
  #
  #   class MyComponent < ApplicationComponent
  #     include StyleCapsule::Component
  #
  #     def component_styles
  #       <<~CSS
  #         .section {
  #           color: red;
  #         }
  #         .heading:hover {
  #           opacity: 0.8;
  #         }
  #       CSS
  #     end
  #   end
  #
  # Class method (static rendering, supports all cache strategies including :file):
  #
  #   class MyComponent < ApplicationComponent
  #     include StyleCapsule::Component
  #     stylesheet_registry cache_strategy: :file  # File caching requires class method
  #
  #     def self.component_styles
  #       <<~CSS
  #         .section {
  #           color: red;
  #         }
  #       CSS
  #     end
  #
  #     def view_template
  #       # Content is automatically wrapped in a scoped element
  #       # No need to manually add data-capsule attribute!
  #       div(class: "section") do
  #         h2(class: "heading") { "Hello" }
  #       end
  #     end
  #   end
  #
  # For testing with a custom scope ID:
  #
  #   class MyComponent < ApplicationComponent
  #     include StyleCapsule::Component
  #     capsule_id "test-capsule-123"  # Use exact capsule ID for testing
  #
  #     def component_styles
  #       <<~CSS
  #         .section { color: red; }
  #       CSS
  #     end
  #   end
  #
  # The CSS will be automatically rewritten from:
  #   .section { color: red; }
  #   .heading:hover { opacity: 0.8; }
  #
  # To:
  #   [data-capsule="a1b2c3d4"] .section { color: red; }
  #   [data-capsule="a1b2c3d4"] .heading:hover { opacity: 0.8; }
  #
  # And the HTML will be automatically wrapped:
  #   <div data-capsule="a1b2c3d4">
  #     <div class="section">...</div>
  #   </div>
  #
  # This ensures styles only apply to elements within the scoped component.
  module Component
    def self.included(base)
      base.extend(ClassMethods)
      base.include(ComponentStylesSupport)

      # Use prepend to wrap view_template method
      base.prepend(ViewTemplateWrapper)

      # Register class for Rails-friendly tracking
      ClassRegistry.register(base)
    end

    module ClassMethods
      include StyleCapsule::ComponentClassMethods
    end

    # Module that wraps view_template to add scoped wrapper
    module ViewTemplateWrapper
      def view_template
        styles = resolve_component_styles
        if styles
          # Render styles first
          render_capsule_styles(styles)

          # Get wrapper tag
          tag = self.class.wrapper_tag

          # Wrap content in scoped element
          public_send(tag, data_capsule: component_capsule) do
            super
          end
        else
          # No styles, render normally
          super
        end
      end
    end

    # Override before_template to render styles (if not already rendered)
    def before_template
      # Styles are rendered in view_template wrapper, but we keep this
      # for components that might call before_template explicitly
      super if defined?(super)
    end

    private

    # Render the style capsule <style> tag
    #
    # Can render in body (default) or register for head rendering via StylesheetRegistry
    #
    # Supports both instance method (def component_styles) and class method (def self.component_styles).
    # File caching is only allowed for class method component_styles.
    # rubocop:disable Metrics/AbcSize -- coordinates head vs body rendering, caching, and registry
    def render_capsule_styles(styles = resolve_component_styles)
      return unless styles

      css_content, source = styles

      scoped_css = scope_css(css_content)
      capsule_id = component_capsule

      # Check if component uses head rendering
      if head_rendering?
        # Register for head rendering instead of rendering in body
        namespace = self.class.stylesheet_namespace

        # Get cache configuration from class
        cache_strategy = self.class.inline_cache_strategy || :none
        cache_ttl = self.class.inline_cache_ttl
        cache_proc = self.class.inline_cache_proc

        # File caching is only allowed for class method component_styles
        if cache_strategy == :file && source != :class
          warn_file_cache_fallback(self.class)
          cache_strategy = :none
          cache_ttl = nil
          cache_proc = nil
        end

        # Generate cache key based on component class and capsule
        cache_key = (cache_strategy != :none) ? "#{self.class.name}:#{capsule_id}" : nil

        StylesheetRegistry.register_inline(
          scoped_css,
          namespace: namespace,
          capsule_id: capsule_id,
          cache_key: cache_key,
          cache_strategy: cache_strategy,
          cache_ttl: cache_ttl,
          cache_proc: cache_proc,
          component_class: self.class,
          stylesheet_link_options: self.class.stylesheet_link_options
        )
      else
        # Render <style> tag in body (HTML5 allows this)
        # CSS content is safe (generated from component code, not user input)
        # Phlex's raw() requires the object to be marked as safe
        # Use Phlex's safe() if available, otherwise fall back to html_safe for test doubles
        style(type: "text/css") do
          safe_content = respond_to?(:safe) ? safe(scoped_css) : scoped_css.html_safe
          raw(safe_content)
        end
      end
    end
    # rubocop:enable Metrics/AbcSize

    # Check if component should use head rendering
    #
    # Checks class-level configuration first, then allows instance override.
    def head_rendering?
      return true if self.class.head_rendering?
      false
    end
  end
end
