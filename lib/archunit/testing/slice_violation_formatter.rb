# frozen_string_literal: true

require_relative 'test_violation'

module ArchUnit
  module Testing
    # Human-readable presentation for slice architecture violations.
    module SliceViolationFormatter
      private

      def slice_dependency(violation)
        relationship = if violation.rule == :contain_dependency
                         'forbidden dependency'
                       else
                         'not allowed by the diagram'
                       end
        heading = "#{violation.source_slice} -> #{violation.target_slice} (#{relationship})"
        TestViolation.new(
          message: 'Slice dependency violation',
          details: aggregated_location_lines(heading, violation.dependency).join("\n")
        )
      end
    end
  end
end
