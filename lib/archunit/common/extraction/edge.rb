# frozen_string_literal: true

require_relative 'import_kind'
require_relative 'dependency_evidence'
require_relative 'location_attributes'

module ArchUnit
  module Common
    module Extraction
      Edge = Data.define(:source, :target, :external, :import_kinds, :evidence) do
        include LocationAttributes

        # `import_locations` keeps where the imports behind the edge are written when `evidence`
        # stays empty, so failure messages can still point at them. It is not a member, so
        # equality, `hash`, `to_h` and JSON reports ignore it.
        # @param import_locations [Array<DependencyEvidence>] import calls behind the edge
        def initialize( # rubocop:disable Metrics/ParameterLists
          source:, target:, external:, import_kinds: [], evidence: [], import_locations: []
        )
          source = immutable_identifier(source, :source)
          target = immutable_identifier(target, :target)
          validate_external(external)
          @import_locations = immutable_evidence(import_locations, :import_locations)
          super(source:, target:, external:, import_kinds: immutable_import_kinds(import_kinds),
                evidence: immutable_evidence(evidence, :evidence))
        end

        # @return [Array<DependencyEvidence>] where the imports behind the edge are written
        # @api private
        attr_reader :import_locations

        # External identifiers and project paths occupy different namespaces.
        def self_dependency?
          !external && source == target
        end

        private

        def location_attributes
          { import_locations: }
        end

        def immutable_identifier(value, attribute)
          unless value.is_a?(String) && !value.empty?
            raise ArgumentError, "#{attribute} must be a non-empty String"
          end

          value.tr('\\', '/').freeze
        end

        def validate_external(value)
          return if [true, false].include?(value)

          raise ArgumentError, 'external must be true or false'
        end

        def immutable_import_kinds(values)
          kinds = Array(values).uniq
          invalid_kinds = kinds.reject { |kind| ImportKind.valid?(kind) }
          unless invalid_kinds.empty?
            raise ArgumentError, "unknown import kinds: #{invalid_kinds.map(&:inspect).join(', ')}"
          end

          kinds.freeze
        end

        def immutable_evidence(values, attribute)
          evidence = Array(values).uniq.freeze
          return evidence if evidence.all?(DependencyEvidence)

          raise ArgumentError, "#{attribute} must contain DependencyEvidence values"
        end
      end
    end
  end
end
