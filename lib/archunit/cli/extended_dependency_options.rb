# frozen_string_literal: true

module ArchUnit
  module CLI
    # Parsing for the opt-in extended dependency detection.
    # @api private
    module ExtendedDependencyOptions
      def extended_dependencies
        @extended_dependencies || false
      end

      private

      def extended_dependency_option(options)
        options.on('--[no-]extended-dependencies',
                   'Opt into File.join, interpolated and send(:require) imports',
                   'and, with constants, literal const_get/constantize') do |value|
          @extended_dependencies = value
        end
      end
    end
  end
end
