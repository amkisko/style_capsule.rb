# frozen_string_literal: true

require "digest/sha1"
# Conditionally require ActiveSupport string extensions if available
# For non-Rails usage, these are optional
# Check first to avoid exception handling overhead in common case (Rails apps)
unless defined?(ActiveSupport) || String.method_defined?(:html_safe)
  begin
    require "active_support/core_ext/string"
  rescue LoadError
    # ActiveSupport not available - core functionality still works
  end
end

# StyleCapsule provides attribute-based CSS scoping for component encapsulation
# in Phlex components, ViewComponent components, and ERB templates.
#
# @example Phlex Component Usage
#   class MyComponent < ApplicationComponent
#     include StyleCapsule::Component
#     style_capsule namespace: :user  # Configure namespace and other settings
#
#     def component_styles
#       <<~CSS
#         .section { color: red; }
#       CSS
#     end
#   end
#
# @example ViewComponent Encapsulation Usage
#   class MyComponent < ApplicationComponent
#     include StyleCapsule::ViewComponent
#     style_capsule namespace: :admin  # Configure namespace and other settings
#
#     def component_styles
#       <<~CSS
#         .section { color: red; }
#         .heading:hover { opacity: 0.8; }
#       CSS
#     end
#
#     def call
#       # Content is automatically wrapped in a scoped element
#       content_tag(:div, class: "section") do
#         content_tag(:h2, "Hello", class: "heading")
#       end
#     end
#   end
#
# @example ViewComponent Helper Usage (for stylesheet registry)
#   class ApplicationComponent < ViewComponent::Base
#     include StyleCapsule::ViewComponentHelper
#   end
#
#   class MyComponent < ApplicationComponent
#     style_capsule namespace: :user  # Configure namespace
#
#     def call
#       register_stylesheet("stylesheets/user/my_component")  # Uses :user namespace automatically
#       content_tag(:div, "Content", class: "section")
#     end
#   end
#
# @example ERB Helper Usage
#   # Helpers are automatically included - no setup required
#   <%= style_capsule do %>
#     <style>.section { color: red; }</style>
#     <div class="section">Content</div>
#   <% end %>
#
#   <%= stylesheet_registry_tags %>
#   <%= stylesheet_registry_tags(namespace: :admin) %>
#
# @example Namespace Support
#   # Eager registrations (boot / class load; process-wide manifest)
#   StyleCapsule::StylesheetRegistry.register_eager('stylesheets/admin/dashboard', namespace: :admin)
#   StyleCapsule::StylesheetRegistry.register_eager('stylesheets/user/profile', namespace: :user)
#
#   # Render-time registrations (request-scoped; also picked up by HeadInjectionMiddleware)
#   StyleCapsule::StylesheetRegistry.register('stylesheets/page', namespace: :user)
#
#   # Render all namespaces (default)
#   <%= stylesheet_registry_tags %>
#
#   # Render specific namespace
#   <%= stylesheet_registry_tags(namespace: :admin) %>
#
# @example File-Based Caching (HTTP Caching)
#   class MyComponent < ApplicationComponent
#     include StyleCapsule::Component
#     style_capsule cache_strategy: :file  # Writes CSS to files for HTTP caching
#   end
#
#   # CSS files are written to app/assets/builds/capsules/
#   # Files are automatically precompiled via: bin/rails assets:precompile
#   # Or manually: bin/rails style_capsule:build
module StyleCapsule
  @isolation_level = :thread

  class << self
    # Request-scoped storage isolation. Default +:thread+. Experimental +:fiber+
    # isolates stylesheet registry request state and helper scope cache per Fiber.
    attr_reader :isolation_level

    def isolation_level=(level)
      normalized = level.to_sym
      unless %i[thread fiber].include?(normalized)
        raise ArgumentError, "isolation_level must be :thread or :fiber, got: #{level.inspect}"
      end

      @isolation_level = normalized
    end
  end

  require_relative "style_capsule/version"
  require_relative "style_capsule/execution_state"
  require_relative "style_capsule/instrumentation"
  require_relative "style_capsule/asset_path"
  require_relative "style_capsule/helper_scope_cache"
  require_relative "style_capsule/css_processor"
  autoload :CssFileWriter, File.expand_path("style_capsule/css_file_writer", __dir__)
  require_relative "style_capsule/stylesheet_registry"
  require_relative "style_capsule/class_registry"
  require_relative "style_capsule/component_styles_support"
  require_relative "style_capsule/component"
  require_relative "style_capsule/standalone_helper"
  require_relative "style_capsule/helper"
  require_relative "style_capsule/phlex_helper"
  require_relative "style_capsule/view_component"
  require_relative "style_capsule/view_component_helper"
  require_relative "style_capsule/component_builder"
  require_relative "style_capsule/railtie" if defined?(Rails) && defined?(Rails::Railtie)
end
