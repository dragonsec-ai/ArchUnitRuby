# frozen_string_literal: true

require 'prism'

module ArchUnit
  module Extraction
    # Calls and bodies that change Ruby's constant lookup for a scope: a superclass and include,
    # prepend or extend add ancestors, const_set and autoload declare constants, and a
    # `class << self` body is a scope of its own, the singleton class. Mixed into ConstantVisitor,
    # whose nesting and declaration methods it uses.
    module ConstantScopeCalls
      # A superclass, or an included, prepended or extended module, as written in owner's scope.
      Ancestor = Data.define(:owner, :name, :nesting)
      SINGLETON_SCOPE = '<singleton>'
      MIXINS = %i[include prepend extend].freeze
      DECLARING_CALLS = %i[const_set autoload].freeze
      CONSTANT_NAME = /\A[A-Z]\w*\z/
      private_constant :MIXINS, :DECLARING_CALLS, :CONSTANT_NAME

      def visit_singleton_class_node(node)
        visit(node.expression)
        previous = @nesting
        @nesting = [singleton_scope(previous.first), *previous]
        visit(node.body)
      ensure
        @nesting = previous if previous
      end

      private

      def record_scope_call(node)
        return unless node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)

        arguments = node.arguments&.arguments || []
        if MIXINS.include?(node.name)
          record_mixins(node.name, arguments)
        elsif DECLARING_CALLS.include?(node.name)
          record_declaring_call(node, arguments.first)
        end
      end

      def record_mixins(call, arguments)
        return if @nesting.empty?

        owner = call == :extend ? singleton_scope(@nesting.first) : @nesting.first
        arguments.each { |argument| record_ancestor(owner, argument) }
      end

      # A name we cannot read could shadow any top-level constant in this scope, so the scope
      # stops falling back to the top level.
      def record_declaring_call(node, argument)
        name = literal_constant_name(argument)
        if name
          define_constant(qualify(name), node, reopening: node.name == :autoload)
        elsif node.name == :const_set && !@nesting.empty?
          @dynamic_namespaces << @nesting.first
        end
      end

      def literal_constant_name(node)
        return unless node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)

        name = node.unescaped
        name if CONSTANT_NAME.match?(name)
      end

      def record_ancestor(owner, node)
        name = static_name(node)
        @ancestors << Ancestor.new(owner:, name:, nesting: @nesting.dup.freeze) if name
      end

      def singleton_scope(scope)
        scope ? "#{scope}::#{SINGLETON_SCOPE}" : SINGLETON_SCOPE
      end
    end
    private_constant :ConstantScopeCalls
  end
end
