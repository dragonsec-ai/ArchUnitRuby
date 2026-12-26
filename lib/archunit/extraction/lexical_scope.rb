# frozen_string_literal: true

module ArchUnit
  module Extraction
    # Ruby's lexical step of constant lookup over the declared project namespaces.
    module LexicalScope
      module_function

      # @param name [String] the constant as written, without a leading `::`
      # @param nesting [Array<String>] enclosing scopes, innermost first
      # @param namespaces [Set<String>] every declared constant name and its prefixes
      # @return [String, nil] the qualified name when a lexical scope declares the head
      def resolve(name, nesting, namespaces)
        head = name.split('::', 2).first
        scope = nesting.find { |candidate| namespaces.include?("#{candidate}::#{head}") }
        "#{scope}::#{name}" if scope
      end
    end
    private_constant :LexicalScope
  end
end
