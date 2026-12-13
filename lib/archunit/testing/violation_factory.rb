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
          kind = violation.negated? ? 'forbidden file' : 'file outside the allowlist'
          TestViolation.new(
            message: "File dependency violation (#{kind})",
            details: location_lines(violation.dependency).join("\n")
          )
        end

        def external_module_dependency(violation)
          kind = violation.negated? ? 'forbidden module' : 'module outside the allowlist'
          TestViolation.new(
            message: "External module dependency violation (#{kind})",
            details: location_lines(violation.dependency).join("\n")
          )
        end

        # One line per reference along the closed path; changing any one breaks this cycle.
        def cycle(violation)
          message = 'Circular dependency detected'
          message += ' (witness, not exhaustive)' if violation.witness?
          TestViolation.new(
            message:, details: violation.cycle.flat_map { |edge| location_lines(edge) }.join("\n")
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

        # Any other Violation: its kind plus its own message or simple fields, never object ids.
        def generic(violation)
          kind = violation.class.name || 'anonymous Violation subclass'
          TestViolation.new(message: "Architecture violation (#{kind})",
                            details: generic_details(violation))
        end

        def generic_details(violation)
          own = violation.message if violation.respond_to?(:message)
          return own if own.is_a?(String) && !own.strip.empty?

          fields = violation.instance_variables.filter_map do |name|
            value = violation.instance_variable_get(name)
            "#{name.to_s.delete_prefix('@')}: #{value.inspect}" if simple_value?(value)
          end
          fields.empty? ? 'It has no printable fields.' : fields.join(', ')
        end

        def simple_value?(value)
          case value
          when String, Symbol, Numeric, true, false, nil then true
          when Array then value.all? { |item| simple_value?(item) }
          else false
          end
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
