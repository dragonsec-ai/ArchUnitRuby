# frozen_string_literal: true

module ArchUnit
  module Extraction
    # The source of a reference as written, without the comments inside it. Only a reference
    # that spans lines can contain a comment, since a comment runs to the end of its line. Lines
    # are joined with "\n" whatever the file's line endings, so the text reads the same on Windows.
    module ReferenceText
      module_function

      # @param location [Prism::Location]
      # @param comments [Array<Prism::Comment>] the comments of the parsed file
      # @return [String]
      def of(location, comments)
        text = location.slice
        return text if location.start_line == location.end_line

        inner = comments.select { |comment| within?(comment.location, location) }
        (inner.empty? ? text : without(text, location.start_offset, inner)).gsub("\r\n", "\n")
      end

      def within?(inner, outer)
        inner.start_offset >= outer.start_offset && inner.end_offset <= outer.end_offset
      end
      private_class_method :within?

      def without(text, start, comments)
        cursor = 0
        kept = comments.sort_by { |comment| comment.location.start_offset }.map do |comment|
          from = comment.location.start_offset - start
          piece = text.byteslice(cursor...from)
          cursor = comment.location.end_offset - start
          piece
        end
        [*kept, text.byteslice(cursor..)].join
      end
      private_class_method :without
    end
    private_constant :ReferenceText
  end
end
