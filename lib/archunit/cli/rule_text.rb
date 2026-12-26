# frozen_string_literal: true

require_relative '../common/fluentapi/rule_description'
require_relative '../testing/failure_formatter'
require_relative '../testing/test_violation'

module ArchUnit
  module CLI
    # Text-only rule output: the rule header, numbered violations and the closing note.
    # JSON reports and baselines keep structured data only.
    # @api private
    class RuleText
      def initialize
        @entries = []
      end

      # Remembers, in report order, what only text output prints for one rule.
      def add(checkable, violations)
        notes = violations.map { |violation| Testing::FailureFormatter.closing_note?([violation]) }
        @entries << [Common::FluentApi::RuleDescription.of(checkable), notes]
      end

      def write(payload, out)
        payload[:rules].zip(@entries) do |rule, (description, _)|
          write_rule(rule, description, out)
        end
        write_closing_note(payload, out)
      end

      private

      def write_rule(rule, description, out)
        out.puts("[#{rule[:status]}] #{rule[:name]}")
        violations = rule[:violations]
        Testing::FailureFormatter.header_lines(
          description, rule[:rationale], color: false, compiled: !violations.empty?
        ).each { |line| out.puts("  #{line}") }
        violations.each.with_index(1) do |violation, number|
          out.puts(violation_lines(number, violation))
        end
      end

      def violation_lines(number, violation)
        text = Testing::TestViolation.new(message: violation[:message],
                                          details: violation[:details])
        Testing::FailureFormatter.violation_lines(number, text, indent: '  ', color: false)
      end

      # Once per failed run, after every rule, when a violation that no baseline accepts is
      # something other than an empty test.
      def write_closing_note(payload, out)
        return unless payload[:status] == 'failed'

        noted = payload[:rules].zip(@entries).any? do |rule, (_, notes)|
          rule[:violations].zip(notes).any? do |violation, note|
            note && violation.dig(:baseline, :status) != 'accepted'
          end
        end
        out.puts('', Testing::FailureFormatter.closing_note(color: false)) if noted
      end
    end
  end
end
