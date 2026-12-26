# frozen_string_literal: true

require_relative '../common/assertion/empty_test_violation'
require_relative 'color_utils'

module ArchUnit
  module Testing
    # Layout shared by test failures and CLI text: the rule header, numbered violations whose
    # continuation lines align under their text, and the closing note.
    # @api private
    module FailureFormatter
      CLOSING_NOTE = 'Architecture rules record deliberate design decisions, so usually the ' \
                     'right fix is to change the code. Edit, skip or loosen this rule only if ' \
                     'your task includes that, or if you are sure the rule itself is wrong or ' \
                     'outdated. Changing or working around a rule just to make the tests pass ' \
                     'or to get unblocked is never the right fix.'
      LABEL_WIDTH = 10

      module_function

      # Rule:, Because: and Compiled: lines; empty when there is nothing to state.
      # @param description [Common::FluentApi::RuleDescription, nil]
      # @param rationale [String, nil]
      # @return [Array<String>]
      def header_lines(description, rationale, color:, compiled: true)
        lines = []
        lines.concat(labeled('Rule:', description.sentence, color, bold: true)) if description
        lines.concat(labeled('Because:', rationale, color)) if rationale
        compiled ? lines + compiled_lines(description, color) : lines
      end

      # "N. message" with every details line aligned under the message.
      # @param violation [TestViolation]
      # @return [Array<String>]
      def violation_lines(number, violation, indent:, color:)
        prefix = "#{indent}#{number}. "
        continuation = ' ' * prefix.length
        details = violation.details.lines(chomp: true).map { |line| "#{continuation}#{line}" }
        [ColorUtils.yellow("#{prefix}#{violation.message}", enabled: color), *details]
      end

      # Whether the note applies: at least one violation is not an empty-test violation.
      def closing_note?(violations)
        violations.any? { |violation| !violation.is_a?(Common::Assertion::EmptyTestViolation) }
      end

      def closing_note(color:)
        ColorUtils.dim(CLOSING_NOTE, enabled: color)
      end

      # A dimmed label and its value, with continuation lines aligned under the value.
      def labeled(label, text, color, bold: false)
        first = ColorUtils.dim(label.ljust(LABEL_WIDTH), enabled: color)
        text.lines(chomp: true).each_with_index.map do |line, index|
          line = ColorUtils.bold(line, enabled: color) if bold
          "#{index.zero? ? first : ' ' * LABEL_WIDTH}#{line}"
        end
      end
      private_class_method :labeled

      def compiled_lines(description, color)
        pairs = description ? description.compiled_patterns : []
        pairs.each_with_index.map do |(pattern, regexp), index|
          label = (index.zero? ? 'Compiled:' : '').ljust(LABEL_WIDTH)
          ColorUtils.dim("#{label}'#{pattern}' = #{regexp.inspect}", enabled: color)
        end
      end
      private_class_method :compiled_lines
    end
  end
end
