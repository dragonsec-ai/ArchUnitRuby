# frozen_string_literal: true

module ArchUnit
  module CLI
    # Parsing and preflight validation for the file cycle report policy.
    # @api private
    module CycleReportingOptions
      def cycle_reporting
        @cycle_reporting || 'exhaustive'
      end

      private

      def cycle_reporting_option(options)
        options.on('--cycle-reporting MODE', %w[exhaustive shortest witness],
                   'File cycles: exhaustive (default), the shortest cycle',
                   'through each file, or one witness per cyclic group') do |value|
          @cycle_reporting = value
        end
      end

      def validate_cycle_reporting
        return if cycle_reporting == 'exhaustive' || %w[help version].include?(command)

        if baseline_path || command == 'baseline'
          raise ArgumentError, "cycle #{cycle_reporting} reporting is incompatible with baselines"
        end
        return if cycle_reporting != 'witness' || command == 'check'

        raise ArgumentError, '--cycle-reporting witness is only valid for check'
      end
    end
  end
end
