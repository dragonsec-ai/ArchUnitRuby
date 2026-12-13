# frozen_string_literal: true

require_relative '../filter'
require_relative 'violation'

module ArchUnit
  module Common
    module Assertion
      # Data describing a rule whose selectors matched no candidates.
      # `subject_kind` names what the selection holds: :file or :class. `alternatives` is true
      # when a candidate needs to match only one of the filters, as for a layer defined by
      # several patterns; otherwise the filters narrow each other.
      class EmptyTestViolation < Violation
        SUBJECT_KINDS = %i[file class].freeze

        attr_reader :filters, :is_negated, :subject_kind

        def initialize(filters:, is_negated: false, subject_kind: :file, alternatives: false)
          @filters = immutable_filters(filters)
          @is_negated = boolean(is_negated, :is_negated)
          unless SUBJECT_KINDS.include?(subject_kind)
            raise ArgumentError, "subject_kind must be one of: #{SUBJECT_KINDS.join(', ')}"
          end

          @subject_kind = subject_kind
          @alternatives = boolean(alternatives, :alternatives)
          super()
        end

        def negated?
          is_negated
        end

        # @return [Boolean] whether matching any one filter selects a candidate
        def alternatives?
          @alternatives
        end

        def ==(other)
          other.instance_of?(self.class) && filters == other.filters &&
            is_negated == other.is_negated && subject_kind == other.subject_kind &&
            alternatives? == other.alternatives?
        end
        alias eql? ==

        def hash
          [self.class, filters, is_negated, subject_kind, alternatives?].hash
        end

        private

        def immutable_filters(values)
          unless values.is_a?(Array) && values.all?(Filter)
            raise ArgumentError, 'filters must be an Array of Filter values'
          end

          values.dup.freeze
        end

        def boolean(value, attribute)
          return value if [true, false].include?(value)

          raise ArgumentError, "#{attribute} must be true or false"
        end
      end
    end
  end
end
