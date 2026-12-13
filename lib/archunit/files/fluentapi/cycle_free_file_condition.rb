# frozen_string_literal: true

require_relative '../../common/fluentapi/checkable'
require_relative '../../common/projection/edge_projections'
require_relative '../../common/projection/project_cycles'
require_relative '../../common/projection/project_edges'
require_relative '../../extraction/extract_graph'
require_relative '../assertion/cycle_free'
require_relative 'file_rule_support'

module ArchUnit
  module Files
    module FluentApi
      # Executable positive rule requiring the selected file graph to be acyclic.
      class CycleFreeFileCondition
        include Common::FluentApi::Checkable

        attr_reader :project_locator, :filters

        def initialize(mood)
          unless mood.is_a?(PositiveMatchPatternFileConditionBuilder)
            raise ArgumentError, 'mood must be a positive file condition builder'
          end

          @project_locator = mood.project_locator
          @filters = mood.filters
          freeze
        end

        # @api private
        def archunit_rule_description
          phrases = Common::FluentApi::RulePhrases
          phrases.description("#{phrases.subject('files', filters)} should have no cycles", filters)
        end

        private

        def perform_check(options)
          views = ArchUnit::Extraction.extract_graph_views(project_locator, options:)
          nodes = FileRuleSupport.selected_nodes(views, filters)
          empty_test = empty_test_violation(
            nodes, filters:, negated: false, options:
          )
          return empty_test if empty_test

          cycle_violations(views.internal_edges, nodes, options)
        end

        def cycle_violations(internal_edges, nodes, options)
          edges = edges_within(internal_edges, nodes)
          Assertion.gather_cycle_violations(cycle_paths(edges, options.cycle_reporting),
                                            witness: options.cycle_reporting == :witness)
        end

        def cycle_paths(edges, reporting)
          projection = Common::Projection
          case reporting
          when :witness then projection.project_cycle_witnesses(edges)
          when :exhaustive then projection.project_cycles(edges)
          else projection.project_shortest_cycles(edges)
          end
        end

        def edges_within(internal_edges, nodes)
          selected_labels = nodes.to_h { |node| [node.label, true] }
          internal_edges.select do |edge|
            selected_labels[edge.source_label] && selected_labels[edge.target_label]
          end
        end
      end
    end
  end
end
