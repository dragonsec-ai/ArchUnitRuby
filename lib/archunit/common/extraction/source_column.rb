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

        # @param location [Prism::Location]
        # @return [Integer]
        def self.of(location)
          column = location.start_character_column + 1
          return column unless location.start_line == 1

          location.start_line_slice.b.start_with?(BYTE_ORDER_MARK) ? column - 1 : column
        end
      end
    end
  end
end
