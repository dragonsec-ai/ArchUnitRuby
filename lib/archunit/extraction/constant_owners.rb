# frozen_string_literal: true

require_relative 'constant_naming'

module ArchUnit
  module Extraction
    # Chooses the file that owns a constant declared in several files, as Zeitwerk would load it:
    # the file whose path names the constant (or its nearest named namespace), else the only file
    # whose declaration does more than nest other declarations. Test files never take ownership
    # from production files. A constant of Ruby or a locked gem is owned only by a file named for
    # it; other files merely reopen it.
    class ConstantOwners
      AMBIGUOUS = :ambiguous
      NONE = [].freeze

      # @param definitions [Hash{String => Array<ConstantIndex::Location>}]
      # @param external [ExternalConstants]
      def initialize(definitions, external)
        @definitions = definitions
        @external = external
        @owners = {}
        @file_constants = Hash.new do |cache, source|
          cache[source] = ConstantNaming.file_constants(source)
        end
      end

      # @return [Array<ConstantIndex::Location>, Symbol] the owning file's declarations of name,
      #   NONE when no project file owns it, or AMBIGUOUS
      def locations(name)
        @owners.fetch(name) { @owners[name] = select(name) }
      end

      private

      def select(name)
        locations = @definitions.fetch(name, NONE)
        return NONE if locations.empty?

        named = named_locations(locations, name)
        return single_owner(named) unless named.empty?
        return NONE if @external.include?(name)

        single_owner(locations)
      end

      def named_locations(locations, name)
        depths = locations.to_h do |location|
          [location, ConstantNaming.naming_depth(@file_constants[location.source], name)]
        end
        deepest = depths.values.max
        deepest.zero? ? NONE : locations.select { |location| depths[location] == deepest }
      end

      def single_owner(locations)
        production = locations.reject { |location| ConstantNaming.test_source?(location.source) }
        candidates = production.empty? ? locations : production
        owner = only_source(candidates) || only_source(candidates.reject(&:reopening))
        owner ? candidates.select { |location| location.source == owner } : AMBIGUOUS
      end

      def only_source(locations)
        sources = locations.map(&:source).uniq
        sources.first if sources.length == 1
      end
    end
    private_constant :ConstantOwners
  end
end
