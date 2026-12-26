# frozen_string_literal: true

require 'prism'
require_relative 'constant_scope_calls'
require_relative 'rails_association_calls'
require_relative 'static_constant_name'

module ArchUnit
  module Extraction
    # Collects declarations and uses with Ruby's lexical (not textual path) nesting.
    # A reference's inherited_scope is the innermost scope, whose ancestors Ruby searches after the
    # lexical scopes and before the top level.
    class ConstantVisitor < Prism::Visitor
      include StaticConstantName
      include ConstantScopeCalls

      # reopening: a class or module body that only nests further declarations
      Definition = Data.define(:name, :line_number, :class_declaration, :reopening)
      Reference = Data.define(:name, :nesting, :inherited_scope, :line_number, :end_line)
      NESTED_DECLARATIONS = [
        Prism::ClassNode, Prism::ModuleNode, Prism::ConstantWriteNode, Prism::ConstantPathWriteNode,
        Prism::ConstantOrWriteNode, Prism::ConstantPathOrWriteNode
      ].freeze

      attr_reader :definitions, :references, :ancestors, :dynamic_namespaces, :associations

      def initialize(namespace_names: nil, rails_associations: false)
        super()
        @namespace_names = namespace_names
        @definitions = []
        @references = []
        @nesting = []
        @ancestors = []
        @dynamic_namespaces = []
        @associations = RailsAssociationCalls.new if rails_associations
      end

      def visit_class_node(node)
        visit_namespace_receiver(node.constant_path)
        visit(node.superclass)
        visit_namespace(node, superclass: node.superclass)
      end

      def visit_module_node(node)
        visit_namespace_receiver(node.constant_path)
        visit_namespace(node, superclass: nil)
      end

      def visit_constant_write_node(node)
        define_constant(qualify(node.name.to_s), node)
        visit(node.value)
      end

      def visit_constant_path_write_node(node)
        visit_namespace_receiver(node.target)
        name = static_name(node.target)
        define_constant(declaration_name(name), node) if name
        visit(node.value)
      end

      # ||= introduces a possible declaration, like a conditional ordinary assignment.
      # This records ownership, not whether the branch executes or what value it stores.
      alias visit_constant_or_write_node visit_constant_write_node
      alias visit_constant_path_or_write_node visit_constant_path_write_node

      def visit_constant_read_node(node)
        record_reference(node.name.to_s, node)
      end

      def visit_constant_path_node(node)
        name = static_name(node)
        name ? record_reference(name, node) : super
      end

      def visit_call_node(node)
        record_scope_call(node)
        super
      end

      private

      def visit_namespace_receiver(path)
        # Only the owner is read; the final name is being declared, not referenced.
        visit(path.parent) if path.is_a?(Prism::ConstantPathNode) && static_name(path)
      end

      def visit_namespace(node, superclass:)
        name = static_name(node.constant_path)
        return unless name

        full_name = declaration_name(name)
        record_namespace(node, full_name, superclass)
        previous = @nesting
        @nesting = [full_name, *previous]
        visit(node.body)
      ensure
        @nesting = previous if previous
      end

      def record_namespace(node, full_name, superclass)
        define_constant(full_name, node.constant_path,
                        class_declaration: node.is_a?(Prism::ClassNode),
                        reopening: superclass.nil? && nesting_only?(node.body))
        return unless superclass

        # The superclass is evaluated in the enclosing scope, before the class body opens.
        record_ancestor(full_name, superclass)
        return unless @associations && !full_name.include?(SINGLETON_SCOPE)

        @associations.collect(full_name, static_name(superclass), node.body)
      end

      def nesting_only?(body)
        body.is_a?(Prism::StatementsNode) &&
          body.body.all? { |statement| NESTED_DECLARATIONS.include?(statement.class) }
      end

      def declaration_name(name)
        return name.delete_prefix('::') if name.start_with?('::') || @nesting.empty?
        return qualify(name) unless name.include?('::')

        head = name.split('::').first
        owner = @nesting.find { |scope| @namespace_names&.include?("#{scope}::#{head}") }
        owner ? "#{owner}::#{name}" : name
      end

      def qualify(name)
        @nesting.empty? ? name : "#{@nesting.first}::#{name}"
      end

      def define_constant(name, node, class_declaration: false, reopening: false)
        line_number = node.location.start_line
        @definitions << Definition.new(name:, line_number:, class_declaration:, reopening:)
      end

      def record_reference(name, node)
        @references << Reference.new(
          name:, nesting: @nesting.dup.freeze, inherited_scope: @nesting.first,
          line_number: node.location.start_line, end_line: node.location.end_line
        )
      end
    end
    private_constant :ConstantVisitor
  end
end
