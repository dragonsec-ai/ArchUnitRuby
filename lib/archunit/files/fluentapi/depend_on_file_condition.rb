# frozen_string_literal: true

require_relative '../../common/fluentapi/checkable'
require_relative '../../common/projection/edge_projections'
require_relative '../../common/projection/project_edges'
require_relative '../../common/regex_factory'
require_relative '../../extraction/extract_graph'
require_relative '../assertion/depend_on_files'
require_relative 'file_rule_support'

module ArchUnit
  module Files
    module FluentApi
      # Executable internal file-dependency rule with chainable object selectors.
      class DependOnFileCondition
        include Common::FluentApi::Checkable

        attr_reader :builder, :project_locator, :subject_filters, :object_filters, :is_negated

        def initialize(builder, object_filters:)
          unless builder.is_a?(DependOnFileConditionBuilder)
            raise ArgumentError, 'builder must be a DependOnFileConditionBuilder'
          end

          @builder = builder
          @project_locator = builder.project_locator
          @subject_filters = builder.subject_filters
          @object_filters = immutable_object_filters(object_filters)
          @is_negated = builder.negated?
          freeze
        end

        def negated?
          is_negated
        end

        # Chained targets must all match, so the sentence joins them with "and".
        # @api private
        def archunit_rule_description
          phrases = Common::FluentApi::RulePhrases
          predicate = is_negated ? 'should not depend on' : 'should only depend on'
          targets = object_filters.map { |filter| phrases.selector(filter) }.join(' and ')
          phrases.description(
            "#{phrases.subject('files', subject_filters)} #{predicate} files #{targets}",
            [*subject_filters, *object_filters]
          )
        end

        # Adds another allowed or forbidden basename using OR semantics.
        # @return [DependOnFileCondition]
        def with_name(pattern, except: nil)
          with_filter(Common::RegexFactory.filename_matcher(pattern, except:))
        end

        # Adds another allowed or forbidden folder using OR semantics.
        # @return [DependOnFileCondition]
        def in_folder(pattern, except: nil)
          with_filter(Common::RegexFactory.folder_matcher(pattern, except:))
        end

        # Adds another allowed or forbidden path using OR semantics.
        # @return [DependOnFileCondition]
        def in_path(pattern, except: nil)
          with_filter(Common::RegexFactory.path_matcher(pattern, except:))
        end

        private

        def immutable_object_filters(values)
          filters = Array(values).dup
          unless !filters.empty? && filters.all?(Common::Filter)
            raise ArgumentError, 'object_filters must contain at least one Filter'
          end

          filters.freeze
        end

        def with_filter(filter)
          with_rationale(self.class.new(builder, object_filters: [*object_filters, filter]))
        end

        def perform_check(options)
          views = ArchUnit::Extraction.extract_graph_views(project_locator, options:)
          nodes = FileRuleSupport.selected_nodes(views, subject_filters)
          empty_test = empty_test_violation(
            nodes, filters: subject_filters, negated: is_negated, options:
          )
          return empty_test if empty_test

          edges = views.internal_edges
          Assertion.gather_file_dependency_violations(
            edges, subject_filters, object_filters, is_negated:
          )
        end
      end
    end
  end
end
