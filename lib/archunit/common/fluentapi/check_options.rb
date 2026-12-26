# frozen_string_literal: true

require_relative '../logging/logging_options'
require_relative '../extraction/source_exclusions'

module ArchUnit
  module Common
    module FluentApi
      # Immutable options shared by every terminal rule check.
      CheckOptions = Data.define(
        :allow_empty_tests, :logging, :clear_cache, :load_paths, :dependency_analysis,
        :rails_imports, :source_exclusions, :rails_associations, :cycle_reporting,
        :extended_dependencies
      ) do
        # Normalizes nil or an existing options value for terminal execution.
        # @param value [CheckOptions, nil]
        # @return [CheckOptions]
        def self.resolve(value)
          return new if value.nil?
          return value if value.is_a?(self)

          raise ArgumentError, 'options must be a CheckOptions value or nil'
        end

        # @param allow_empty_tests [Boolean] permit a selector that finds no subjects
        # @param logging [LoggingOptions, nil] per-check logging configuration
        # @param clear_cache [Boolean] rebuild the dependency graph for this check
        # @param load_paths [Array<String, Pathname>] additional project-contained source roots
        # @param dependency_analysis [Symbol] :imports or opt-in :imports_and_constants
        # @param rails_imports [Boolean] opt into static Rails require_dependency syntax
        # @param rails_associations [Boolean] opt into explicit Rails association class names
        # @param source_exclusions [Array<String>] additional project-relative source globs
        # @param cycle_reporting [Symbol] every cycle path (:exhaustive), the :shortest cycle
        #   through each file on a cycle, or one :witness per cyclic component
        # @param extended_dependencies [Boolean] opt into File.join, interpolated, sent and
        #   reflective literal dependencies
        def initialize( # rubocop:disable Metrics/ParameterLists
          allow_empty_tests: false, logging: nil, clear_cache: false, load_paths: [],
          dependency_analysis: :imports, rails_imports: false, source_exclusions: [],
          rails_associations: false, cycle_reporting: :exhaustive, extended_dependencies: false
        )
          validate_boolean(allow_empty_tests, :allow_empty_tests)
          validate_logging(logging)
          validate_boolean(clear_cache, :clear_cache)
          validate_rails_options(rails_imports, rails_associations)
          validate_boolean(extended_dependencies, :extended_dependencies)
          load_paths = immutable_load_paths(load_paths)
          source_exclusions = Common::Extraction::SourceExclusions.normalize(source_exclusions)
          validate_modes(dependency_analysis, cycle_reporting)

          super
        end

        # @return [Boolean] whether an empty subject selection is allowed
        def allow_empty_tests?
          allow_empty_tests
        end

        # @return [Boolean] whether this check rebuilds the cached graph
        def clear_cache?
          clear_cache
        end

        def constant_references?
          dependency_analysis == :imports_and_constants
        end

        def rails_imports?
          rails_imports
        end

        def rails_associations?
          rails_associations
        end

        # @return [Boolean] whether the opt-in File.join, interpolation, send and literal
        #   const_get/constantize dependencies are resolved
        def extended_dependencies?
          extended_dependencies
        end

        private

        def validate_modes(dependency_analysis, cycle_reporting)
          unless %i[imports imports_and_constants].include?(dependency_analysis)
            raise ArgumentError, 'dependency_analysis must be :imports or :imports_and_constants'
          end
          return if %i[exhaustive shortest witness].include?(cycle_reporting)

          raise ArgumentError, 'cycle_reporting must be :exhaustive, :shortest or :witness'
        end

        def validate_rails_options(imports, associations)
          validate_boolean(imports, :rails_imports)
          validate_boolean(associations, :rails_associations)
        end

        def validate_boolean(value, attribute)
          return if [true, false].include?(value)

          raise ArgumentError, "#{attribute} must be true or false"
        end

        def validate_logging(value)
          return if value.nil? || value.is_a?(Logging::LoggingOptions)

          raise ArgumentError, 'logging must be a LoggingOptions value or nil'
        end

        def immutable_load_paths(value)
          unless value.is_a?(Array)
            raise ArgumentError, 'load_paths must be an Array of non-empty paths'
          end

          value.map { |path| immutable_load_path(path) }.uniq.freeze
        end

        def immutable_load_path(value)
          value = value.to_path if value.respond_to?(:to_path)
          unless value.is_a?(String) && !value.empty?
            raise ArgumentError, 'load_paths must be an Array of non-empty paths'
          end

          value.tr('\\', '/').delete_suffix('/').freeze
        end
      end
    end
  end
end
