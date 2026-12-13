# frozen_string_literal: true

require_relative '../common/assertion/empty_test_violation'
require_relative '../common/fluentapi/rule_phrases'
require_relative '../common/identifier_text'
require_relative 'test_violation'

module ArchUnit
  module Testing
    # Explains why an empty selection fails and how to allow it deliberately.
    module EmptyTestFormatter
      NOUNS = { file: %w[file files], class: %w[class classes] }.freeze
      CLASS_SELECTORS = {
        constants: 'constant', namespaces: 'namespace', ancestors: 'ancestor'
      }.freeze
      OPT_OUT = 'ArchUnit::CheckOptions.new(allow_empty_tests: true)'
      private_constant :NOUNS, :CLASS_SELECTORS, :OPT_OUT

      private

      # A CLI configuration cannot pass CheckOptions; it allows an empty selection per rule.
      def with_cli_switch(formatted, violation, rule_name)
        return formatted unless violation.is_a?(Common::Assertion::EmptyTestViolation)

        switch = "rule(#{rule_name.inspect}, allow_empty_tests: true)"
        TestViolation.new(
          message: formatted.message,
          details: formatted.details.sub("#{OPT_OUT}.", "#{OPT_OUT} (CLI: #{switch}).")
        )
      end

      def empty_test(violation)
        selectors = violation.filters.map { |filter| Common::FluentApi::RulePhrases.written(filter) }
        conjunction = violation.alternatives? ? 'or' : 'and'
        empty_selection(violation.subject_kind, selectors, conjunction)
      end

      def empty_class_selection(violation)
        selectors = CLASS_SELECTORS.flat_map do |kind, word|
          violation.scope.fetch(kind, []).map do |name|
            "#{word} '#{Common::IdentifierText.utf8(name)}'"
          end
        end
        empty_selection(:class, selectors)
      end

      def empty_selection(kind, selectors, conjunction = 'and')
        singular, plural = NOUNS.fetch(kind)
        TestViolation.new(
          message: empty_selection_summary(singular, plural, selectors.join(" #{conjunction} ")),
          details: empty_selection_details(plural)
        )
      end

      def empty_selection_details(plural)
        [
          "This check is deliberate: a rule that selects no #{plural} always passes and " \
          'protects nothing.',
          "Usually the pattern has a typo, or the #{plural} were moved or renamed.",
          'If the selection is meant to be empty, or you have another clear reason, you can ' \
          "turn this check off with #{OPT_OUT}."
        ].join("\n")
      end

      def empty_selection_summary(singular, plural, selection)
        if selection.empty?
          return "Empty test: this rule found no #{plural} to check, so it checks nothing."
        end

        "Empty test: no #{singular} matches #{selection} " \
          "(the #{plural} this rule checks), so it checks nothing."
      end
    end
  end
end
