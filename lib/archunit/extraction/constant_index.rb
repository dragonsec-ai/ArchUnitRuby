# frozen_string_literal: true

require_relative 'constant_ancestry'
require_relative 'constant_dependency_edge'
require_relative 'constant_owners'
require_relative 'constant_visitor'
require_relative 'external_constants'
require_relative 'lexical_scope'
require_relative 'rails_association_edges'

module ArchUnit
  module Extraction
    # Bounded project definition index. Unknown/ambiguous names never invent file targets.
    # A reference resolves as Ruby looks it up: the lexical scopes, then the project-declared
    # ancestors of the innermost scope, then the top level. ConstantOwners then picks the file.
    class ConstantIndex
      Location = Data.define(:source, :line_number, :class_declaration, :reopening)
      MAX_NAMESPACE_PASSES = 8

      # @param root [Pathname, nil] the project root, whose lockfile names the gems' constants
      def initialize(analyses, root: nil, profile: nil, rails_associations: false)
        @analyses = analyses
        @profile = profile
        @rails_associations = rails_associations
        @visitors = stabilized_visitors
        @definitions = definition_locations
        @owners = ConstantOwners.new(@definitions, ExternalConstants.load(root))
        @namespaces = namespace_names(@visitors)
        @dynamic_namespaces = @visitors.values.flat_map(&:dynamic_namespaces).to_set
        @ancestry = ConstantAncestry.new(@visitors.values.flat_map(&:ancestors), @namespaces)
      end

      def edges(include_constants: true)
        edges = include_constants ? constant_edges : []
        edges.concat(association_edges) if @rails_associations
        edges
      end

      private

      def constant_edges
        @visitors.flat_map do |source, visitor|
          visitor.references.filter_map { |reference| resolve_edge(source, reference) }
        end
      end

      def association_edges
        resolver = RailsAssociationEdges.new(@definitions, @owners, @ancestry, @profile)
        @visitors.flat_map { |source, visitor| resolver.from(source, visitor.associations.sites) }
      end

      def stabilized_visitors
        visitors = collect
        MAX_NAMESPACE_PASSES.times do
          names = namespace_names(visitors)
          visitors = collect(namespace_names: names)
          return visitors if namespace_names(visitors) == names
        end
        unresolved_count = visitors.values.sum { |visitor| visitor.references.length }
        @profile&.increment(:unresolved_constant_references, unresolved_count)
        record_unstable_associations(visitors) if @rails_associations
        {}
      end

      def record_unstable_associations(visitors)
        count = visitors.values.sum { |visitor| visitor.associations.sites.length }
        @profile&.increment(:rails_association_sites, count)
        @profile&.increment(:unresolved_rails_associations, count)
      end

      def collect(namespace_names: nil)
        @analyses.to_h do |source, result|
          visitor = ConstantVisitor.new(namespace_names:, rails_associations: @rails_associations)
          visitor.visit(result.value)
          [source, visitor]
        end
      end

      def namespace_names(visitors)
        visitors.values.flat_map(&:definitions).each_with_object(Set.new) do |definition, names|
          parts = definition.name.split('::')
          parts.length.times { |index| names << parts.take(index + 1).join('::') }
        end
      end

      def definition_locations
        map = Hash.new { |hash, key| hash[key] = [] }
        @visitors.each do |source, visitor|
          visitor.definitions.each do |definition|
            map[definition.name] << Location.new(
              source:, line_number: definition.line_number,
              class_declaration: definition.class_declaration, reopening: definition.reopening
            )
          end
        end
        map
      end

      def resolve_edge(source, reference)
        name = resolve_name(reference)
        locations = name ? @owners.locations(name) : ConstantOwners::NONE
        return unresolved(:ambiguous_constant_references) if locations == ConstantOwners::AMBIGUOUS
        return unresolved(:unresolved_constant_references) if locations.empty?

        kind = Common::Extraction::ImportKind::CONSTANT_REFERENCE
        ConstantDependencyEdge.build(source, reference, locations.first, kind)
      end

      def resolve_name(reference)
        name = reference.name
        return name.delete_prefix('::') if name.start_with?('::')

        lexical = LexicalScope.resolve(name, reference.nesting, @namespaces)
        return lexical if lexical

        scope = reference.inherited_scope
        ancestor = @ancestry.declaring_ancestor(scope, name.split('::', 2).first)
        return "#{ancestor}::#{name}" if ancestor
        return if @dynamic_namespaces.include?(scope)

        name
      end

      def unresolved(counter)
        @profile&.increment(counter)
        nil
      end
    end
    private_constant :ConstantIndex
  end
end
