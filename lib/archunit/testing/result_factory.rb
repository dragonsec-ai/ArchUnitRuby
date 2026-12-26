# frozen_string_literal: true

require_relative '../common/assertion/violation'
require_relative '../common/fluentapi/rule_description'
require_relative 'color_utils'
require_relative 'failure_formatter'
require_relative 'test_result'
require_relative 'violation_factory'

module ArchUnit
  # Violation presentation and test-framework integration.
  module Testing
    # Shapes a violation collection into one framework-neutral test result.
    class ResultFactory
      class << self
        # @param rationale [String, nil] the rule's `because` reason, printed in the header
        # @param description [Common::FluentApi::RuleDescription, nil] internal rule sentence;
        #   any other value is ignored, so a description never breaks a failure message
        def from_violations(
          violations, color: nil, expected_to_pass: true, rationale: nil, description: nil
        )
          validate_violations(violations)
          validate_expected_to_pass(expected_to_pass)
          color = resolve_color(color)
          header = header_lines(description, rationale, color)
          if violations.empty?
            empty_result(header, color, expected_to_pass)
          else
            failing_result(violations, header, color, expected_to_pass)
          end
        end

        private

        def header_lines(description, rationale, color)
          validate_rationale(rationale)
          description = nil unless description.is_a?(Common::FluentApi::RuleDescription)
          FailureFormatter.header_lines(description, rationale&.strip, color:)
                          .map { |line| "  #{line}" }
        end

        def validate_rationale(value)
          return if value.nil? || (value.is_a?(String) && !value.strip.empty?)

          raise ArgumentError, 'rationale must be a non-empty String or nil'
        end

        def passing_result(color)
          message = ColorUtils.green('No architecture violations found.', enabled: color)
          TestResult.new(passed: true, message:)
        end

        def empty_result(header, color, expected_to_pass)
          return passing_result(color) if expected_to_pass

          message = 'Expected architecture violations, but none were found.'
          message = ColorUtils.bold(ColorUtils.red(message, enabled: color), enabled: color)
          message = [message, '', *header].join("\n") unless header.empty?
          TestResult.new(passed: false, message:)
        end

        # A negated expectation that finds violations passes; its message is never shown, so
        # only a failing result states the rule and its reason.
        def failing_result(violations, header, color, expected_to_pass)
          header = [] unless expected_to_pass
          TestResult.new(
            passed: !expected_to_pass,
            message: failure_message(violations, header, color)
          )
        end

        def failure_message(violations, header, color)
          lines = [failure_title(violations.length, color), '']
          lines.push(*header, '') unless header.empty?
          lines.push(*numbered_violations(violations, color))
          noted = FailureFormatter.closing_note?(violations)
          lines.push(FailureFormatter.closing_note(color:)) if noted
          lines.join("\n").rstrip
        end

        # Every violation is followed by a blank line.
        def numbered_violations(violations, color)
          violations.each.with_index(1).flat_map do |violation, number|
            test_violation = ViolationFactory.from_violation(violation)
            [*FailureFormatter.violation_lines(number, test_violation, indent: '  ', color:), '']
          end
        end

        def failure_title(count, color)
          noun = count == 1 ? 'violation' : 'violations'
          title = "Found #{count} architecture #{noun}:"
          ColorUtils.bold(ColorUtils.red(title, enabled: color), enabled: color)
        end

        def validate_violations(values)
          return if values.is_a?(Array) && values.all?(Common::Assertion::Violation)

          raise ArgumentError, 'violations must be an Array of Violation values'
        end

        def validate_expected_to_pass(value)
          return if [true, false].include?(value)

          raise ArgumentError, 'expected_to_pass must be true or false'
        end

        def resolve_color(value)
          return ColorUtils.supported? if value.nil?
          return value if [true, false].include?(value)

          raise ArgumentError, 'color must be true, false, or nil'
        end
      end

      private_class_method :new
    end
  end
end
