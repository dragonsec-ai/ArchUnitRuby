# frozen_string_literal: true

require_relative '../../common/fluentapi/checkable'
require_relative '../../common/projection/edge_projections'
require_relative '../../common/projection/project_edges'
require_relative '../../common/regex_factory'
require_relative '../../extraction/extract_graph'
require_relative '../assertion/depend_on_external_modules'
require_relative 'file_rule_support'

module ArchUnit
  module Files
    module FluentApi
      # Executable external-module rule with OR-combined module selectors.
      class DependOnExternalModuleCondition
        include Common::FluentApi::Checkable

        attr_reader :builder, :project_locator, :subject_filters, :module_filters, :is_negated

        def initialize(builder, module_filters:)
          unless builder.is_a?(DependOnExternalModuleConditionBuilder)
            raise ArgumentError, 'builder must be a DependOnExternalModuleConditionBuilder'
          end

          @builder = builder
          @project_locator = builder.project_locator
          @subject_filters = builder.subject_filters
          @module_filters = immutable_module_filters(module_filters)
          @is_negated = builder.negated?
          freeze
        end

        def negated?
          is_negated
        end

        # @api private
        def archunit_rule_description
          phrases = Common::FluentApi::RulePhrases
          predicate = is_negated ? 'should not depend on' : 'should only depend on'
          modules = phrases.list(module_filters.map { |filter| phrases.written(filter) }, 'or')
          phrases.description(
            "#{phrases.subject('files', subject_filters)} #{predicate} external modules " \
            "matching #{modules}",
            [*subject_filters, *module_filters]
          )
        end

        # Adds another external module pattern using OR semantics.
        # @return [DependOnExternalModuleCondition]
        def matching(module_name, except: nil)
          filter = Common::RegexFactory.path_matcher(module_name, except:)
          with_rationale(self.class.new(builder, module_filters: [*module_filters, filter]))
        end

        private

        def immutable_module_filters(values)
          filters = Array(values).dup
          unless !filters.empty? && filters.all?(Common::Filter)
            raise ArgumentError, 'module_filters must contain at least one Filter'
          end

          filters.freeze
        end

        def perform_check(options)
          views = ArchUnit::Extraction.extract_graph_views(project_locator, options:)
          nodes = FileRuleSupport.selected_nodes(views, subject_filters)
          empty_test = empty_test_violation(
            nodes, filters: subject_filters, negated: is_negated, options:
          )
          return empty_test if empty_test

          edges = views.external_edges
          Assertion.gather_external_module_dependency_violations(
            edges, subject_filters, module_filters, is_negated:
          )
        end
      end
    end
  end
end
