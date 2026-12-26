# frozen_string_literal: true

module ArchUnit
  module Extraction
    # The class name Rails derives from an association name, using ActiveSupport 8.1's default
    # English inflections. A project's own inflection rules are not read; acronyms are matched
    # loosely by the caller instead.
    module RailsInflector
      COLLECTIONS = %i[has_many has_and_belongs_to_many].freeze
      # ActiveSupport's singular rules, irregular words first, in the order Rails applies them.
      SINGULARS = [
        [/(z)ombies$/i, '\1ombie'], [/(z)ombie$/i, '\1ombie'], [/(m)oves$/i, '\1ove'],
        [/(m)ove$/i, '\1ove'], [/(s)exes$/i, '\1ex'], [/(s)ex$/i, '\1ex'],
        [/(c)hildren$/i, '\1hild'], [/(c)hild$/i, '\1hild'], [/(m)en$/i, '\1an'],
        [/(m)an$/i, '\1an'], [/(p)eople$/i, '\1erson'], [/(p)erson$/i, '\1erson'],
        [/(database)s$/i, '\1'], [/(quiz)zes$/i, '\1'], [/(matr)ices$/i, '\1ix'],
        [/(vert|ind)ices$/i, '\1ex'], [/^(ox)en/i, '\1'], [/(alias|status)(es)?$/i, '\1'],
        [/(octop|vir)(us|i)$/i, '\1us'], [/^(a)x[ie]s$/i, '\1xis'],
        [/(cris|test)(is|es)$/i, '\1is'], [/(shoe)s$/i, '\1'], [/(o)es$/i, '\1'],
        [/(bus)(es)?$/i, '\1'], [/^(m|l)ice$/i, '\1ouse'], [/(x|ch|ss|sh)es$/i, '\1'],
        [/(m)ovies$/i, '\1ovie'], [/(s)eries$/i, '\1eries'], [/([^aeiouy]|qu)ies$/i, '\1y'],
        [/([lr])ves$/i, '\1f'], [/(tive)s$/i, '\1'], [/(hive)s$/i, '\1'],
        [/([^f])ves$/i, '\1fe'], [/(^analy)(sis|ses)$/i, '\1sis'],
        [/((a)naly|(b)a|(d)iagno|(p)arenthe|(p)rogno|(s)ynop|(t)he)(sis|ses)$/i, '\1sis'],
        [/([ti])a$/i, '\1um'], [/(n)ews$/i, '\1ews'], [/(ss)$/i, '\1'], [/s$/i, '']
      ].freeze
      UNCOUNTABLE =
        /\b(?:equipment|information|rice|money|species|series|fish|sheep|jeans|police)\Z/i
      private_constant :COLLECTIONS, :SINGULARS, :UNCOUNTABLE

      module_function

      # @param macro [Symbol] belongs_to, has_one, has_many or has_and_belongs_to_many
      # @param name [String] the association name, such as "payments"
      # @return [String] the derived class name, such as "Payment"
      def class_name(macro, name)
        camelize(COLLECTIONS.include?(macro) ? singularize(name) : name)
      end

      def singularize(word)
        return word if word.empty? || UNCOUNTABLE.match?(word)

        rule, replacement = SINGULARS.find { |pattern, _| pattern.match?(word) }
        rule ? word.sub(rule, replacement) : word
      end

      def camelize(term)
        term.sub(/^[a-z\d]*/, &:capitalize).gsub(%r{(?:_|(/))([a-z\d]*)}i) do
          "#{'::' if Regexp.last_match(1)}#{Regexp.last_match(2).capitalize}"
        end
      end
    end
    private_constant :RailsInflector
  end
end
