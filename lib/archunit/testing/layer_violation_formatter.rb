# frozen_string_literal: true

module ArchUnit
  module Testing
    # Human-readable presentation for structured layer violations.
    module LayerViolationFormatter
      private

      def layer_dependency(violation)
        edge = violation.dependency
        sentence = "Layer #{quoted(violation.source_layer)} #{layer_relationship(violation)} " \
                   "#{quoted(violation.target_layer)} via #{quoted(edge.source_label)} -> " \
                   "#{quoted(edge.target_label)}."
        TestViolation.new(
          message: 'Layer dependency violation', details: sentence_with_locations(sentence, edge)
        )
      end

      def layer_relationship(violation)
        return 'depends on forbidden layer' if violation.rule == :may_not_depend_on_layers

        'depends on layer outside its allowlist'
      end
    end
  end
end
