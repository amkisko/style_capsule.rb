# frozen_string_literal: true

require_relative "response_chunks"

module StyleCapsule
  # Injects stylesheets registered during body rendering into +<head>+ on the same request.
  #
  # Layouts call +stylesheet_registry_tags+ before the body, so +register_stylesheet+ in
  # components runs too late for that call. This middleware appends pending link/style tags
  # immediately before +</head>+ once the full HTML response is available.
  class HeadInjectionMiddleware
    EXCLUDED_STATUS = [204, 205, 206].freeze
    HTML_CONTENT_TYPE = /\A\s*text\/html\s*(?:;|\z)/i
    INVALIDATED = /\A(?:content-length|transfer-encoding|etag|last-modified|content-md5|digest|content-digest|repr-digest)\z/i

    def initialize(app)
      @app = app
    end

    def call(env)
      result = @app.call(env)
      status, headers, response = result
      eligible = eligible?(env, status, headers)
      unless eligible && response.respond_to?(:to_ary)
        pass_through(env, eligible, response)
        return result
      end

      pending = StylesheetRegistry.pending_request_stylesheets
      return result if pending.empty?

      maybe_inject_head_styles(status, headers, response, env, pending)
    rescue
      StylesheetRegistry.clear
      raise
    end

    private

    def pass_through(env, eligible, response)
      StylesheetRegistry.clear unless eligible
      callbacks = env["rack.response_finished"]
      return if !callbacks || response.respond_to?(:to_ary)

      # A server can complete on a different Fiber after the original request was reset.
      files = StylesheetRegistry.request_stylesheet_files
      inline = StylesheetRegistry.request_inline_stylesheets
      callbacks << proc do
        files.clear
        inline.clear
      end
    end

    def build_view(env, response)
      env["action_controller.instance"]&.view_context
    rescue
      response.close if response.respond_to?(:close)
      raise
    end

    def maybe_inject_head_styles(status, headers, response, env, pending)
      # Registry snapshots put all files before inline entries.
      view_context = build_view(env, response) if pending.first[:file_path]
      # Rack to_ary owns closing the source. Never enumerate or return it afterwards.
      chunks = response.to_ary
      ResponseChunks.rewrite(chunks, pending, view_context) do |output, size|
        [status, rewritten_headers(headers, size), output]
      end || [status, headers, chunks]
    end

    def rewritten_headers(headers, size)
      length = headers.key?("content-type") ? "content-length" : "Content-Length"
      updated = headers.dup
      updated.delete_if { |name, _| INVALIDATED.match?(name) }
      updated[length] = size.to_s
      updated
    end

    def eligible?(env, status, headers)
      return false if env["REQUEST_METHOD"] == "HEAD" || headers["rack.hijack"]
      return false unless (200..299).cover?(status) && !EXCLUDED_STATUS.include?(status)

      type = headers["content-type"] || headers["Content-Type"]
      type.is_a?(String) && HTML_CONTENT_TYPE.match?(type) && transformable?(headers)
    end

    def transformable?(headers)
      return false if headers["content-range"] || headers["Content-Range"]
      return false if headers["content-encoding"] || headers["Content-Encoding"]

      control = headers["cache-control"] || headers["Cache-Control"]
      !control || !control.to_s.match?(/\bno-transform\b/i)
    end
  end
end
