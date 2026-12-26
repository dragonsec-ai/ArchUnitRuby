# frozen_string_literal: true

module ArchUnit
  module Extraction
    # Compiles discovery-invariant glob decisions once; matching itself is pure.
    # Literal names, root-anchored literal paths and `**/literal/path` suffixes are compared as
    # strings, with the same result File.fnmatch? would give; everything else is a glob.
    # @api private
    class SourcePatternMatcher
      FLAGS = File::FNM_DOTMATCH | File::FNM_PATHNAME
      GLOB = /[*?\[]/
      ANY_DEPTH = '**/'
      private_constant :GLOB, :ANY_DEPTH

      def initialize(patterns)
        @basenames = {}
        @paths = {}
        @suffixes = []
        @globs = []
        patterns.each { |pattern| compile(pattern) }
        [@basenames, @paths, @suffixes, @globs].each(&:freeze)
        freeze
      end

      def excluded?(identifier, basename)
        @basenames.key?(basename) || @paths.key?(identifier) || suffix?(identifier) ||
          @globs.any? do |pattern, path_pattern|
            File.fnmatch?(pattern, path_pattern ? identifier : basename, FLAGS)
          end
      end

      private

      def suffix?(identifier)
        @suffixes.any? do |tail, nested|
          identifier == tail || identifier.end_with?(nested)
        end
      end

      def compile(pattern)
        candidate = pattern.delete_prefix('/')
        path_pattern = pattern.start_with?('/') || candidate.include?('/')
        if !path_pattern && !candidate.match?(GLOB)
          @basenames[candidate.freeze] = true
        elsif path_pattern && !candidate.match?(GLOB)
          @paths[candidate.freeze] = true
        else
          compile_glob(candidate, path_pattern)
        end
      end

      def compile_glob(candidate, path_pattern)
        tail = candidate.delete_prefix(ANY_DEPTH)
        if candidate.start_with?(ANY_DEPTH) && !tail.empty? && !tail.match?(GLOB)
          @suffixes << [tail.freeze, "/#{tail}".freeze].freeze
        else
          @globs << [candidate.freeze, path_pattern].freeze
        end
      end
    end
    private_constant :SourcePatternMatcher
  end
end
