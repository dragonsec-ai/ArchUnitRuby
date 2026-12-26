# frozen_string_literal: true

require 'pathname'

module ArchUnit
  module Extraction
    # Gem names from the project's `Gemfile.lock` or `gems.locked`. The lockfile is read as text
    # in binary mode, so every platform sees the same lines, and it is never evaluated.
    # @api private
    class LockedGems
      LOCKFILES = %w[Gemfile.lock gems.locked].freeze
      SPEC = /\A {4}([A-Za-z0-9][A-Za-z0-9._-]*) \(/
      PATH_REQUIREMENT = /\A {6}([A-Za-z0-9][A-Za-z0-9._-]*)/
      DEPENDENCY = /\A {2}([A-Za-z0-9][A-Za-z0-9._-]*)/
      MAX_LINES = 100_000
      private_constant :LOCKFILES, :SPEC, :PATH_REQUIREMENT, :DEPENDENCY, :MAX_LINES

      # @return [Array<String>] gems from remote (GEM) and git (GIT) sources; PATH gems are
      #   usually the project's own code
      attr_reader :remote

      # @return [Array<String>] gems the project asks for itself: its DEPENDENCIES and the
      #   requirements of its PATH gems, such as a gemspec's runtime dependencies
      attr_reader :direct

      # @param root [Pathname, String, nil] the project root
      # @return [LockedGems] empty when there is no readable lockfile
      def self.load(root)
        lockfile = root && LOCKFILES.map { |name| Pathname(root).join(name) }.find(&:file?)
        new(lockfile ? File.foreach(lockfile, mode: 'rb').first(MAX_LINES) : [])
      rescue SystemCallError, IOError
        new([])
      end

      # @param lines [Array<String>] lockfile lines
      def initialize(lines)
        @remote = []
        @direct = []
        section = nil
        lines.each do |line|
          section = line.strip unless line.start_with?(' ')
          collect(section, line)
        end
        @remote = @remote.uniq.freeze
        @direct = @direct.uniq.freeze
        freeze
      end

      private

      def collect(section, line)
        case section
        when 'GEM', 'GIT' then add(@remote, SPEC, line)
        when 'PATH' then add(@direct, PATH_REQUIREMENT, line)
        when 'DEPENDENCIES' then add(@direct, DEPENDENCY, line)
        end
      end

      def add(names, pattern, line)
        match = pattern.match(line)
        names << match[1] if match
      end
    end
  end
end
