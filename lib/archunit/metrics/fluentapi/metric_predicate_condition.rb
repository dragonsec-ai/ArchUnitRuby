# frozen_string_literal: true

require_relative '../../common/fluentapi/checkable'
require_relative 'logged_metric'
require_relative 'metric_rule_description'
require_relative '../assertion/metric_predicate'

module ArchUnit
  module Metrics
    module FluentApi
      # Executable arbitrary predicate over one selected built-in metric.
      class MetricPredicateCondition
        include Common::FluentApi::Checkable

        attr_reader :selection, :predicate

        def initialize(selection:, predicate:)
          unless selection.is_a?(MetricSelection)
            raise ArgumentError, 'selection must be a MetricSelection'
          end
          raise ArgumentError, 'predicate must respond to call' unless predicate.respond_to?(:call)

          @selection = selection
          @predicate = predicate.dup.freeze
          freeze
        end

        # @api private
        def archunit_rule_description
          MetricRuleDescription.for(
            selection.scope, selection.metric.subject_type,
            "should have #{selection.metric.name} satisfying the given predicate"
          )
        end

        private

        def perform_check(options)
          subjects = selection.scope.__send__(
            :subjects_for, selection.metric.subject_type, options:
          )
          empty_test = empty_selection(subjects, options)
          return empty_test if empty_test

          Assertion.gather_metric_predicate_violations(
            subjects, LoggedMetric.wrap(selection.metric), predicate
          )
        end

        def empty_selection(subjects, options)
          subject_kind = MetricRuleDescription.subject_kind(selection.metric.subject_type)
          empty_test_violation(
            subjects, filters: selection.scope.filters, negated: false, options:, subject_kind:
          )
        end
      end
    end
  end
end
