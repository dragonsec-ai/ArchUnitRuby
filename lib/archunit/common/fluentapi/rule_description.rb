# frozen_string_literal: true

require_relative '../filter'

module ArchUnit
  module Common
    module FluentApi
      # What a rule states about itself in a failure header: one sentence with the patterns as
      # written, and each glob next to the regular expression it compiled to. Not public API; the
      # wording can change in any release.
      # @api private
      RuleDescription = Data.define(:sentence, :compiled_patterns) do
        # The description of a built-in rule, or nil for any other Checkable. Never raises:
        # describing a rule must not hide its violations.
        # @return [RuleDescription, nil]
        def self.of(checkable)
          return unless checkable.respond_to?(:archunit_rule_description)

          value = checkable.archunit_rule_description
          value if value.is_a?(self)
        rescue StandardError
          nil
        end

        # @param sentence [String]
        # @param compiled_patterns [Array<Array(String, Regexp)>] glob and compiled expression
        def initialize(sentence:, compiled_patterns: [])
          unless sentence.is_a?(String) && !sentence.strip.empty?
            raise ArgumentError, 'sentence must be a non-empty String'
          end

          pairs = Array(compiled_patterns).uniq
          unless pairs.all? { |pair| pair in [String, Regexp] }
            raise ArgumentError, 'compiled_patterns must contain [String, Regexp] pairs'
          end

          super(sentence: sentence.dup.freeze, compiled_patterns: pairs.map(&:freeze).freeze)
        end
      end
    end
  end
end
