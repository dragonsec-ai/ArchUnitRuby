# frozen_string_literal: true

require_relative 'constant_dependency_edge'

module ArchUnit
  module Extraction
    # Bounded Active Record name lookup over the same definitions as constant analysis.
    class RailsAssociationEdges
      BASES = %w[ActiveRecord::Base ApplicationRecord].freeze
      private_constant :BASES

      # @param definitions [Hash{String => Array<ConstantIndex::Location>}]
      # @param owners [ConstantOwners]
      # @param ancestry [ConstantAncestry]
      def initialize(definitions, owners, ancestry, profile)
        @definitions = definitions
        @owners = owners
        @ancestry = ancestry
        @profile = profile
      end

      def from(source, sites)
        sites = sites.select { |site| model?(site.model) }
        @profile&.increment(:rails_association_sites, sites.length)
        sites.filter_map { |site| resolve(source, site) }
      end

      private

      # A class whose project-declared superclass chain reaches Active Record.
      def model?(name)
        @models ||= {}
        @models.fetch(name) { @models[name] = @ancestry.reaches?(name, BASES) }
      end

      def resolve(source, site)
        locations = candidate_locations(site)
        return unmodeled(:ambiguous_rails_associations) if locations == ConstantOwners::AMBIGUOUS
        return unmodeled(:unresolved_rails_associations) if locations.empty?

        location = locations.find(&:class_declaration)
        return unmodeled(:unresolved_rails_associations) unless location

        ConstantDependencyEdge.build(source, site, location, Common::Extraction::ImportKind::RAILS_ASSOCIATION)
      end

      def candidate_locations(site)
        return ConstantOwners::NONE unless site.name

        name = known_candidate(site)
        name ? @owners.locations(name) : ConstantOwners::NONE
      end

      # Rails camelizes an inferred name with the app's acronyms (OAuth, ActivityPub), which are
      # not read here, so an inferred name may also match one declared name loosely.
      def known_candidate(site)
        names = candidates(site)
        exact = names.find { |candidate| @definitions.key?(candidate) }
        return exact if exact || !site.inferred

        names.lazy.filter_map { |candidate| loose_match(candidate) }.first
      end

      def loose_match(candidate)
        @loose ||= @definitions.keys.group_by { |name| loose(name) }
        matches = @loose.fetch(loose(candidate), [])
        matches.first if matches.length == 1
      end

      def loose(name)
        name.downcase.delete('_')
      end

      def candidates(site)
        name = site.name
        return [name.delete_prefix('::')] if name.start_with?('::')

        parts = site.model.split('::')
        prefixed = parts.length.downto(1).map do |length|
          "#{parts.take(length).join('::')}::#{name}"
        end
        parts.last == name ? [name, *prefixed] : [*prefixed, name]
      end

      def unmodeled(counter)
        @profile&.increment(counter)
        nil
      end
    end
    private_constant :RailsAssociationEdges
  end
end
