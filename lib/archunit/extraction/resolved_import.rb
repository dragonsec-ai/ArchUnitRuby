# frozen_string_literal: true

require_relative '../common/extraction/import_kind'

module ArchUnit
  module Extraction
    # `column` (one-based character column) and `text` (without comments) locate the import
    # call as written.
    ResolvedImport = Data.define(:module_name, :import_kind, :line_number, :resolved_path,
                                 :end_line, :column, :text) do
      def initialize( # rubocop:disable Metrics/ParameterLists
        module_name:, import_kind:, line_number:, resolved_path: nil, end_line: line_number,
        column: nil, text: nil
      )
        validate_module_name(module_name)
        validate_import_kind(import_kind)
        validate_line_number(line_number)
        validate_line_number(end_line)
        validate_resolved_path(resolved_path)
        validate_reference(column, text)

        module_name = module_name.dup.freeze
        resolved_path = resolved_path&.tr('\\', '/')&.freeze
        text = text&.dup&.freeze
        super
      end

      private

      def validate_module_name(value)
        return if value.is_a?(String) && !value.empty?

        raise ArgumentError, 'module_name must be a non-empty String'
      end

      def validate_import_kind(value)
        return if Common::Extraction::ImportKind.valid?(value)

        raise ArgumentError, "unknown import kind: #{value.inspect}"
      end

      def validate_line_number(value)
        return if value.is_a?(Integer) && value.positive?

        raise ArgumentError, 'line_number must be a positive Integer'
      end

      def validate_resolved_path(value)
        return if value.nil? || (value.is_a?(String) && !value.empty?)

        raise ArgumentError, 'resolved_path must be nil or a non-empty String'
      end

      def validate_reference(column, text)
        return if (column.nil? || (column.is_a?(Integer) && column.positive?)) &&
                  (text.nil? || text.is_a?(String))

        raise ArgumentError, 'column must be nil or a positive Integer, and text nil or a String'
      end
    end
  end
end
