# frozen_string_literal: true

require_relative '../../common/fluentapi/rule_phrases'

module ArchUnit
  module Slices
    module FluentApi
      # Opens slice rule sentences with the slice definition as written.
      # @api private
      module SliceRuleDescription
        module_function

        # @return [Common::FluentApi::RuleDescription]
        def for(projection, predicate)
          phrases = Common::FluentApi::RulePhrases
          definition = projection.definition
          return phrases.description("slices #{predicate}", []) unless definition

          words = definition.pattern.is_a?(Regexp) ? 'defined by regex' : 'defined by'
          phrases.description(
            "slices #{words} #{phrases.written(definition)} #{predicate}", [definition]
          )
        end

        # The selector an empty slice selection reports.
        def filters(projection)
          projection.definition ? [projection.definition] : []
        end
      end
    end
  end
end
