# frozen_string_literal: true

require_relative 'rule_description'

module ArchUnit
  module Common
    module FluentApi
      # Shared wording for rule sentences, quoting every pattern as the user wrote it.
      # @api private
      module RulePhrases
        SELECTORS = {
          filename: 'with name', path_without_filename: 'in folder', path: 'in path',
          classname: 'with class name matching'
        }.freeze
        GLOB_SYNTAX = /[*?\[]/
        private_constant :SELECTORS, :GLOB_SYNTAX

        module_function

        # @return [RuleDescription] the sentence plus every glob compiled by these filters
        def description(sentence, filters)
          RuleDescription.new(sentence:, compiled_patterns: compiled_patterns(filters))
        end

        # "files in folder 'app/**' and with name '*.rb'", or the bare noun without filters.
        def subject(noun, filters)
          return noun if filters.empty?

          "#{noun} #{filters.map { |filter| selector(filter) }.join(' and ')}"
        end

        # "in folder 'app/**' except 'app/legacy/**'"
        def selector(filter)
          words = filter.matching == :exact ? 'in file' : SELECTORS.fetch(filter.target)
          "#{words} #{written(filter)}"
        end

        # "'app/**' except 'app/legacy/**'": the pattern and its exclusions as written.
        def written(filter)
          excluded = filter.exclusions.map { |exclusion| pattern(exclusion) }.uniq
          text = pattern(filter)
          excluded.empty? ? text : "#{text} except #{excluded.join(', ')}"
        end

        # A glob or path in quotes, a Regexp in its literal form.
        def pattern(filter)
          value = filter.pattern || filter.regexp
          value.is_a?(Regexp) ? value.inspect : "'#{value}'"
        end

        # "a", "a and b", "a, b and c"
        def list(items, conjunction = 'and')
          return items.join if items.length < 2

          "#{items[0...-1].join(', ')} #{conjunction} #{items.last}"
        end

        def compiled_patterns(filters)
          filters.flat_map { |filter| [filter, *filter.exclusions] }.filter_map do |filter|
            [filter.pattern, filter.regexp] if glob?(filter)
          end
        end

        def glob?(filter)
          filter.matching == :partial && filter.pattern.is_a?(String) &&
            filter.pattern.match?(GLOB_SYNTAX)
        end
        private_class_method :compiled_patterns, :glob?
      end
    end
  end
end
