# frozen_string_literal: true

require_relative 'import_kind'

module ArchUnit
  module Common
    module Extraction
      # Source-level support for a file dependency, without implying runtime execution.
      # `column` is the one-based character column of the reference; `text` is its source as
      # written, without comments.
      DependencyEvidence = Data.define(
        :source, :kind, :name, :line_number, :end_line, :target_line_number, :column, :text
      ) do
        # Keywords mirror this immutable source span.
        def initialize( # rubocop:disable Metrics/ParameterLists
          source:, kind:, name:, line_number:, end_line: line_number, target_line_number: nil,
          column: nil, text: nil
        )
          validate_identity(source, kind, name)
          validate_lines(line_number, end_line, target_line_number)
          validate_reference(column, text)
          source = source.tr('\\', '/').freeze
          name = name.dup.freeze
          text = text&.dup&.freeze
          super
        end

        private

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
