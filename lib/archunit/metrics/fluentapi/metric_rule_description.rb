# frozen_string_literal: true

require_relative '../../common/fluentapi/rule_phrases'
require_relative '../extraction/distance_info'
require_relative '../extraction/metric_info'

module ArchUnit
  module Metrics
    module FluentApi
      # Opens metric rule sentences with what the scope selects: classes or files.
      # @api private
      module MetricRuleDescription
        EXPECTATIONS = {
          below: 'below', above: 'above', equal: 'equal to',
          below_or_equal: 'below or equal to', above_or_equal: 'above or equal to'
        }.freeze

        module_function

        # @return [Common::FluentApi::RuleDescription]
        def for(scope, subject_type, predicate)
          phrases = Common::FluentApi::RulePhrases
          noun = subject_kind(subject_type) == :class ? 'classes' : 'files'
          phrases.description(
            "#{phrases.subject(noun, scope.filters)} #{predicate}", scope.filters
          )
        end

        # :class for class metrics, :file for file and distance metrics.
        def subject_kind(subject_type)
          subject_type == Extraction::ClassInfo ? :class : :file
        end
      end
    end
  end
end
