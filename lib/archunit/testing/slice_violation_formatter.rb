# frozen_string_literal: true

require_relative 'test_violation'

module ArchUnit
  module Testing
    # Human-readable presentation for slice architecture violations.
    module SliceViolationFormatter
      private

      def slice_dependency(violation)
        sentence = "Slice #{quoted(violation.source_slice)} #{slice_relationship(violation)} " \
                   "#{quoted(violation.target_slice)}."
        TestViolation.new(
          message: 'Slice dependency violation',
          details: sentence_with_locations(sentence, violation.dependency)
        )
      end

      def slice_relationship(violation)
        return 'depends on forbidden slice' if violation.rule == :contain_dependency

        'has a dependency not allowed by the diagram on'
      end
    end
  end
end
