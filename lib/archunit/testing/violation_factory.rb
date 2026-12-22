# frozen_string_literal: true

require_relative '../common/assertion/empty_test_violation'
require_relative '../common/assertion/violation'
require_relative '../files/assertion/custom_file_condition'
require_relative '../files/assertion/cycle_free'
require_relative '../files/assertion/depend_on_external_modules'
require_relative '../files/assertion/depend_on_files'
require_relative '../files/assertion/matching_files'
require_relative '../files/assertion/named_calls'
require_relative '../layers/assertion/layer_dependency_violation'
require_relative '../metrics/assertion/custom_metric'
require_relative '../metrics/assertion/metric_predicate'
require_relative '../metrics/assertion/metric_threshold'
require_relative '../metrics/assertion/metric_zone'
require_relative '../slices/assertion/slice_dependency_violation'
require_relative '../common/fluentapi/rule_phrases'
require_relative 'dependency_location_formatter'
require_relative 'empty_test_formatter'
require_relative 'generic_violation_formatter'
require_relative 'layer_violation_formatter'
require_relative 'metric_violation_formatter'
require_relative 'method_signature_formatter'
require_relative 'named_call_formatter'
require_relative 'slice_violation_formatter'
require_relative 'test_violation'

module ArchUnit
  # Violation presentation and test-framework integration.
  module Testing
    # The sole mapping from structured violation data to human-readable prose.
    class ViolationFactory
      extend DependencyLocationFormatter
      extend EmptyTestFormatter
      extend GenericViolationFormatter
      extend LayerViolationFormatter
      extend MetricViolationFormatter
      extend MethodSignatureFormatter
      extend NamedCallFormatter
      extend SliceViolationFormatter

      FORMATTERS = MethodSignatureFormatter::FORMATTERS.merge(
        Common::Assertion::EmptyTestViolation => :empty_test,
        Files::Assertion::FilePatternViolation => :file_pattern,
        Files::Assertion::FileDependencyViolation => :file_dependency,
        Files::Assertion::ExternalModuleDependencyViolation => :external_module_dependency,
        Files::Assertion::CycleViolation => :cycle,
        Files::Assertion::CustomFileViolation => :custom_file,
        Files::Assertion::NamedCallViolation => :named_call,
        Layers::Assertion::LayerDependencyViolation => :layer_dependency,
        Slices::Assertion::SliceDependencyViolation => :slice_dependency
      ).merge(MetricViolationFormatter::FORMATTERS).freeze

      class << self
        # @param cli_rule [String, nil] internal, for the CLI: the name of the configuration
        #   rule, so that an empty test also names the switch the configuration can set
        def from_violation(violation, cli_rule: nil)
          unless violation.is_a?(Common::Assertion::Violation)
            raise ArgumentError, 'violation must be a Violation'
          end

          formatter = FORMATTERS.find { |type, _method| violation.is_a?(type) }&.last
          formatted = formatter ? send(formatter, violation) : generic(violation)
          cli_rule ? with_cli_switch(formatted, violation, cli_rule) : formatted
        end

        private

        def file_pattern(violation)
          relationship = violation.negated? ? 'matches forbidden' : 'does not match required'
          TestViolation.new(
            message: 'File pattern violation',
            details: "File '#{violation.projected_node.label}' #{relationship} " \
                     "#{describe_filter(violation.check_filter)}."
          )
        end

        def file_dependency(violation)
          relationship = if violation.negated?
                           'depends on forbidden file'
                         else
                           'depends on file outside the allowed target set'
                         end
          file_edge('File dependency violation', relationship, violation.dependency)
        end

        def external_module_dependency(violation)
          relationship = if violation.negated?
                           'depends on forbidden external module'
                         else
                           'depends on external module outside the allowlist'
                         end
          file_edge('External module dependency violation', relationship, violation.dependency)
        end

        # The sentence 1.x printed, then where each reference is.
        def file_edge(message, relationship, edge)
          sentence = "File #{quoted(edge.source_label)} #{relationship} " \
                     "#{quoted(edge.target_label)}."
          TestViolation.new(message:, details: sentence_with_locations(sentence, edge))
        end

        # The path, then one line per reference along it; changing any one breaks this cycle.
        def cycle(violation)
          label = violation.witness? ? 'Cycle witness (not exhaustive)' : 'Cycle'
          path = violation.path.map { |name| printable(name.to_s) }.join(' -> ')
          references = violation.cycle.flat_map { |edge| location_lines(edge) }
          TestViolation.new(
            message: 'Circular dependency detected',
            details: ["#{label}: #{path}.", *references].join("\n")
          )
        end

        def custom_file(violation)
          relationship = if violation.negated?
                           'matched the forbidden predicate'
                         else
                           'failed the predicate'
                         end
          TestViolation.new(
            message: violation.message,
            details: "File '#{violation.file_info.path}' #{relationship}."
          )
        end

        def describe_filter(filter)
          target = {
            filename: 'filename',
            path_without_filename: 'folder',
            path: 'path',
            classname: 'class name'
          }.fetch(filter.target)
          "#{target} pattern #{Common::FluentApi::RulePhrases.written(filter)}"
        end
      end

      private_class_method :new
    end
  end
end
