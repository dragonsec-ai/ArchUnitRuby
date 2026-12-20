# frozen_string_literal: true

module ArchUnit
  module Testing
    # Describes a violation type without a formatter of its own: its kind plus its own message or
    # simple fields, never object ids.
    module GenericViolationFormatter
      private

      def generic(violation)
        kind = violation.class.name || 'anonymous Violation subclass'
        TestViolation.new(message: "Architecture violation (#{kind})",
                          details: generic_details(violation))
      end

      def generic_details(violation)
        own = own_message(violation)
        return own if own.is_a?(String) && !own.strip.empty?

        fields = violation.instance_variables.filter_map do |name|
          value = violation.instance_variable_get(name)
          "#{name.to_s.delete_prefix('@')}: #{value.inspect}" if simple_value?(value)
        end
        fields.empty? ? 'It has no printable fields.' : fields.join(', ')
      end

      # A message that needs arguments or raises counts as no message, so that a custom violation
      # class never makes formatting fail.
      def own_message(violation)
        violation.message if violation.respond_to?(:message)
      rescue StandardError, NotImplementedError
        nil
      end

      def simple_value?(value)
        case value
        when String, Symbol, Numeric, true, false, nil then true
        when Array then value.all? { |item| simple_value?(item) }
        else false
        end
      end
    end
  end
end
