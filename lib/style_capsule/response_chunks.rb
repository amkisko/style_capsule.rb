# frozen_string_literal: true

module StyleCapsule
  # @api private
  module ResponseChunks
    PREFIX_BYTES = 16_384

    def self.rewrite(chunks, pending, view_context, &block)
      size = chunks.sum(&:bytesize)
      return rewrite_small(chunks, pending, view_context, &block) if size <= PREFIX_BYTES

      offset = head_offset(chunks)
      tags = StylesheetRegistry.head_tags(pending, view_context) if offset
      StylesheetRegistry.clear
      yield insert(chunks, offset, tags), size + tags.bytesize if tags && !tags.empty?
    end

    def self.rewrite_small(chunks, pending, view_context)
      body = join_chunks(chunks)
      return unless StylesheetRegistry.inject_head_stylesheets!(body, view_context, pending)

      yield [body], body.bytesize
    end

    def self.join_chunks(chunks)
      body = chunks.join
      body.force_encoding(Encoding::BINARY) unless body.valid_encoding?
      body
    rescue Encoding::CompatibilityError
      chunks.map(&:b).join
    end

    def self.head_offset(chunks)
      return MarkupScanner.head_boundary(chunks.first.b) if chunks.length == 1

      probe_prefix(chunks)
    end

    def self.probe_prefix(chunks)
      prefix = String.new(capacity: PREFIX_BYTES, encoding: Encoding::BINARY)
      count = append_prefix(prefix, chunks)
      raw_start = nil
      boundary = MarkupScanner.head_boundary(prefix) { |start| raw_start = start }
      return boundary unless boundary.nil?
      return if count == chunks.length

      # With no partial end tag, raw text cannot end before the next '<'.
      if count && raw_start && !prefix.byteindex("<", raw_start)
        return resume_raw_text(chunks, count, prefix)
      end

      MarkupScanner.head_boundary(join_chunks(chunks))
    end

    # Keep whole chunks for raw-text continuation unless a single chunk exceeds the probe.
    def self.append_prefix(prefix, chunks)
      count = 0
      chunks.each do |chunk|
        break if prefix.bytesize >= PREFIX_BYTES

        if chunk.bytesize > PREFIX_BYTES
          prefix.append_as_bytes(chunk.byteslice(0, PREFIX_BYTES))
          return nil
        end
        prefix.append_as_bytes(chunk)
        count += 1
      end
      count
    end

    def self.resume_raw_text(chunks, count, prefix)
      skipped = 0
      while count < chunks.length && !chunks[count].include?("<")
        skipped += chunks[count].bytesize
        count += 1
      end
      return if count == chunks.length

      boundary = MarkupScanner.head_boundary(join_chunks([prefix, *chunks.drop(count)]))
      boundary + skipped if boundary
    end

    def self.insert(chunks, offset, tags)
      index = 0
      while offset >= chunks[index].bytesize
        offset -= chunks[index].bytesize
        index += 1
      end
      chunk = chunks[index]
      tags.force_encoding(Encoding::BINARY) if chunk.encoding == Encoding::BINARY
      return chunks.dup.insert(index, tags) if offset.zero?

      split_chunk(chunks, index, offset, tags)
    end

    def self.split_chunk(chunks, index, offset, tags)
      chunk = chunks[index]
      pieces = [chunk.byteslice(0, offset), tags, chunk.byteslice(offset, chunk.bytesize - offset)]
      return pieces if chunks.size == 1

      output = chunks.dup
      output[index, 1] = pieces
      output
    end
    private_class_method :probe_prefix, :rewrite_small, :split_chunk, :append_prefix, :resume_raw_text, :join_chunks, :head_offset, :insert
  end
end
