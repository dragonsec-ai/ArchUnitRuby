# frozen_string_literal: true

module ArchUnit
  module Common
    module Extraction
      # One-based character column of a Prism location, counted as editors and RuboCop count
      # it: by characters, not bytes, and without a UTF-8 byte order mark on the first line.
      # @api private
      module SourceColumn
        BYTE_ORDER_MARK = "\xEF\xBB\xBF".b.freeze
        private_constant :BYTE_ORDER_MARK

        # Counts only the characters of the location's own line before it: Prism's
        # `start_character_column` counts again from the start of a non-ASCII file on every
        # call, which makes extraction quadratic in the size of such a file.
        # @param location [Prism::Location]
        # @return [Integer]
        def self.of(location)
          before = location.start_line_slice
          column = before.length + 1
          return column unless location.start_line == 1

          before.b.start_with?(BYTE_ORDER_MARK) ? column - 1 : column
        end
      end
    end
  end
end
