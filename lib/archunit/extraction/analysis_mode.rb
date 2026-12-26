# frozen_string_literal: true

require 'pathname'
require_relative 'locked_gems'

module ArchUnit
  module Extraction
    # Chooses the analysis for `dependency_analysis: :auto`, the default. Rails and Zeitwerk
    # load constants without `require`, so imports alone would miss most of their dependencies.
    # Only paths and the lockfile text are read; no project code is loaded.
    # @api private
    module AnalysisMode
      APPLICATION = 'config/application.rb'
      AUTOLOADERS = %w[rails railties zeitwerk].freeze
      private_constant :APPLICATION, :AUTOLOADERS

      module_function

      # @param options [ArchUnit::CheckOptions]
      # @param root [Pathname, String] the located project root
      # @return [ArchUnit::CheckOptions] the options with an explicit analysis mode
      def resolve(options, root)
        return options unless options.dependency_analysis == :auto

        options.with(dependency_analysis: detect(root))
      end

      # A project is autoloaded when it has `config/application.rb`, or when its lockfile shows
      # that it depends on rails, railties or zeitwerk itself (directly or through its gemspec).
      # @param root [Pathname, String] the project root
      # @return [Symbol] :imports_and_constants for an autoloaded project, otherwise :imports
      def detect(root)
        root = Pathname(root)
        autoloaded = root.join(APPLICATION).file? ||
                     LockedGems.load(root).direct.intersect?(AUTOLOADERS)
        autoloaded ? :imports_and_constants : :imports
      end
    end
  end
end
