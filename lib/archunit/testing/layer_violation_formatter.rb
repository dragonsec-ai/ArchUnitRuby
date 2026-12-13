# frozen_string_literal: true

module ArchUnit
  module Testing
    # Human-readable presentation for structured layer violations.
    module LayerViolationFormatter
      private

      def layer_dependency(violation)
        heading = "#{violation.source_layer} -> #{violation.target_layer} " \
                  "(#{layer_relationship(violation)})"
        TestViolation.new(
          message: 'Layer dependency violation',
          details: aggregated_location_lines(heading, violation.dependency).join("\n")
        )
      end

      def layer_relationship(violation)
        return 'forbidden layer' if violation.rule == :may_not_depend_on_layers

        "outside the allowlist of '#{violation.source_layer}'"
      end
    end
  end
end
