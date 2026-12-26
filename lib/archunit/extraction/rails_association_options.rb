# frozen_string_literal: true

require 'prism'
require_relative 'rails_inflector'

module ArchUnit
  module Extraction
    # Recognizes explicit literal keyword options, not arbitrary Ruby option expressions.
    module RailsAssociationOptions
      CLASS_NAME = /\A(?:::)?[A-Z]\w*(?:::[A-Z]\w*)*\z/
      INDIRECT = %w[through as source_type anonymous_class].freeze
      private_constant :CLASS_NAME, :INDIRECT

      # The association's class as written in class_name:, or derived from its name as Rails does
      # when no class_name is given.
      # @param node [Prism::CallNode] a macro call
      # @param inherited [Hash] options of enclosing with_options blocks
      # @return [Array(String, Prism::Node), Array(String, nil), nil] the class name and the literal
      #   it was read from (nil when inferred), or nil when the options cannot be read
      def self.target(node, inherited = {})
        arguments = node.arguments&.arguments || []
        options = call_options(arguments)
        return unless options

        options = inherited.merge(options)
        return if indirect?(options)

        options.key?('class_name') ? explicit(options['class_name']) : inferred(node, arguments)
      end

      # @return [Hash, nil] the literal keyword options of a with_options call
      def self.scope_options(arguments)
        keyword_options(arguments.first) if arguments.length == 1 &&
                                            arguments.first.is_a?(Prism::KeywordHashNode)
      end

      def self.explicit(value)
        literal = class_name_literal(value)
        [literal.unescaped, literal] if literal
      end

      def self.inferred(node, arguments)
        name = RailsInflector.class_name(node.name, arguments.first.unescaped)
        [name, nil] if name.ascii_only? && CLASS_NAME.match?(name)
      end

      def self.class_name_literal(value)
        return unless value.is_a?(Prism::StringNode) || value.is_a?(Prism::SymbolNode)

        name = value.unescaped
        value if name.ascii_only? && CLASS_NAME.match?(name)
      end

      # A symbol name, an optional literal lambda scope and optional literal keyword options.
      def self.call_options(arguments)
        name, *rest = arguments
        return unless name.is_a?(Prism::SymbolNode)

        rest.shift if rest.first.is_a?(Prism::LambdaNode)
        return {} if rest.empty?

        keyword_options(rest.first) if rest.length == 1 && rest.first.is_a?(Prism::KeywordHashNode)
      end

      def self.keyword_options(node)
        node.elements.each_with_object({}) do |entry, options|
          return nil unless entry.is_a?(Prism::AssocNode) && entry.key.is_a?(Prism::SymbolNode)

          key = entry.key.unescaped
          return nil if options.key?(key)

          options[key] = entry.value
        end
      end

      def self.indirect?(options)
        return true if INDIRECT.any? { |key| options.key?(key) }

        polymorphic = options['polymorphic']
        polymorphic && !polymorphic.is_a?(Prism::FalseNode) && !polymorphic.is_a?(Prism::NilNode)
      end
      private_class_method :explicit, :inferred, :class_name_literal, :call_options,
                           :keyword_options, :indirect?
    end
    private_constant :RailsAssociationOptions
  end
end
