# frozen_string_literal: true

require_relative 'import_kind'
require_relative 'location_attributes'

module ArchUnit
  module Common
    module Extraction
      # Source-level support for a file dependency, without implying runtime execution.
      DependencyEvidence = Data.define(
        :source, :kind, :name, :line_number, :end_line, :target_line_number
      ) do
        include LocationAttributes

        # Keywords mirror this immutable source span. `column` and `text` locate the reference
        # for failure messages; they are not members, so equality, `hash`, `to_h` and JSON
        # reports ignore them.
        # @param column [Integer, nil] one-based character column of the reference
        # @param text [String, nil] the reference as written, without comments
        def initialize( # rubocop:disable Metrics/ParameterLists
          source:, kind:, name:, line_number:, end_line: line_number, target_line_number: nil,
          column: nil, text: nil
        )
          validate_identity(source, kind, name)
          validate_lines(line_number, end_line, target_line_number)
          validate_reference(column, text)
          @column = column
          @text = text&.dup&.freeze
          super(source: source.tr('\\', '/').freeze, kind:, name: name.dup.freeze, line_number:,
                end_line:, target_line_number:)
        end

        # @return [Integer, nil] the one-based character column of the reference, when known
        attr_reader :column

        # @return [String, nil] the reference as written, without comments, when known
        attr_reader :text

        private

        def location_attributes
          { column:, text: }
        end

        def validate_reference(column, text)
          return if (column.nil? || positive_line?(column)) && (text.nil? || text.is_a?(String))

          raise ArgumentError, 'evidence requires a positive column and String source text'
        end

        def validate_identity(source, kind, name)
          return if source.is_a?(String) && name.is_a?(String) && ImportKind.valid?(kind)

          raise ArgumentError, 'evidence requires a source, name, and valid dependency kind'
        end

        def validate_lines(first, last, target)
          valid = positive_line?(first) && positive_line?(last) && last >= first
          return if valid && (target.nil? || positive_line?(target))

          raise ArgumentError, 'evidence requires valid source line numbers'
        end

        def positive_line?(value)
          value.is_a?(Integer) && value.positive?
        end
      end
    end
  end
end
