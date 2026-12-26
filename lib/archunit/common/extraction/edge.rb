# frozen_string_literal: true

require_relative 'import_kind'
require_relative 'dependency_evidence'
require_relative 'location_attributes'

module ArchUnit
  module Common
    module Extraction
      Edge = Data.define(:source, :target, :external, :import_kinds, :evidence) do
        include LocationAttributes

        # `reference_locations` keeps the exact locations for failure messages, even when
        # `evidence` is empty or compares references on the same line as equal. It is not a
        # member, so equality, `hash`, `to_h` and structured evidence ignore it.
        # @param reference_locations [Array<DependencyEvidence>] occurrences behind the edge
        def initialize( # rubocop:disable Metrics/ParameterLists
          source:, target:, external:, import_kinds: [], evidence: [], reference_locations: evidence
        )
          source = immutable_identifier(source, :source)
          target = immutable_identifier(target, :target)
          validate_external(external)
          @reference_locations = immutable_locations(reference_locations)
          super(source:, target:, external:, import_kinds: immutable_import_kinds(import_kinds),
                evidence: immutable_evidence(evidence, :evidence))
        end

        # @return [Array<DependencyEvidence>] where the references behind the edge are written
        # @api private
        attr_reader :reference_locations

        # Replacing evidence also replaces its locations unless an explicit sidecar is supplied.
        def with(**changes)
          if changes.key?(:evidence) && !changes.key?(:reference_locations)
            changes[:reference_locations] = changes[:evidence]
          end
          super
        end

        # External identifiers and project paths occupy different namespaces.
        def self_dependency?
          !external && source == target
        end

        private

        def location_attributes
          { reference_locations: }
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

        def immutable_locations(values)
          immutable_evidence(values, :reference_locations) { |item| [item, item.column, item.text] }
        end

        def immutable_evidence(values, attribute, &identity)
          evidence = Array(values)
          return evidence.uniq(&identity).freeze if evidence.all?(DependencyEvidence)

          raise ArgumentError, "#{attribute} must contain DependencyEvidence values"
        end
      end
    end
  end
end
