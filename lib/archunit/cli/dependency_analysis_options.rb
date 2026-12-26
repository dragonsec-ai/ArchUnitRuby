# frozen_string_literal: true

require_relative '../extraction/analysis_mode'
require_relative 'baseline_document'

module ArchUnit
  module CLI
    # Parsing for --dependency-analysis. Without it the mode is chosen for the project, except
    # that a check against a baseline keeps the mode its entries were recorded with, so baselines
    # written by 1.2 and earlier keep matching.
    # @api private
    module DependencyAnalysisOptions
      MODES = %w[auto imports imports_and_constants].freeze
      private_constant :MODES

      private

      def dependency_analysis_option(options)
        options.on('--dependency-analysis MODE', MODES,
                   'Static analysis mode (default: auto, which is imports_and_constants',
                   'for Rails and Zeitwerk projects and imports otherwise)') do |value|
          @requested_dependency_analysis = value
        end
      end

      def resolved_dependency_analysis
        requested = @requested_dependency_analysis
        return requested if requested && requested != 'auto'

        (recorded_dependency_analysis unless requested) ||
          Extraction::AnalysisMode.detect(project_root).to_s
      end

      # The mode that every entry of the checked baseline was recorded with, when they agree.
      # An unreadable baseline is reported by the baseline run itself.
      def recorded_dependency_analysis
        return unless command == 'check' && baseline_path

        modes = recorded_modes(baseline_path)
        modes.first if modes.one? && MODES.include?(modes.first)
      end

      def recorded_modes(path)
        BaselineDocument.load(path).flat_map { |entry| entry['context'] }
                        .filter_map { |context| context['dependency_analysis'] }.uniq
      rescue ArgumentError, SystemCallError
        []
      end
    end
  end
end
