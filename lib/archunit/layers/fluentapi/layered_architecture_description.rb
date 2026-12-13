# frozen_string_literal: true

require_relative '../../common/fluentapi/rule_phrases'

module ArchUnit
  module Layers
    module FluentApi
      # States a layer policy as one sentence: each layer's selectors, then each policy.
      # @api private
      module LayeredArchitectureDescription
        # @api private
        def archunit_rule_description
          return if layer_definitions.empty?

          phrases = Common::FluentApi::RulePhrases
          sentence = phrases.list(layer_definitions.map { |definition| layer_phrase(definition) })
          policies = policy_phrases
          sentence = "#{sentence}, where #{phrases.list(policies)}" unless policies.empty?
          phrases.description(sentence, layer_definitions.flat_map(&:filters))
        end

        private

        def layer_phrase(definition)
          phrases = Common::FluentApi::RulePhrases
          selectors = definition.filters.map do |filter|
            written = phrases.written(filter)
            filter.target == :path_without_filename ? "folder #{written}" : written
          end
          "layer '#{definition.name}' defined by #{phrases.list(selectors, 'or')}"
        end

        def policy_phrases
          phrases = Common::FluentApi::RulePhrases
          allowed = allowed_dependencies.map do |source, targets|
            next "'#{source}' may not depend on any other layer" if targets.empty?

            "'#{source}' may only depend on #{phrases.list(quoted(targets))}"
          end
          forbidden = forbidden_dependencies.map do |source, targets|
            "'#{source}' may not depend on #{phrases.list(quoted(targets), 'or')}"
          end
          allowed + forbidden
        end

        def quoted(names)
          names.map { |name| "'#{name}'" }
        end
      end
    end
  end
end
