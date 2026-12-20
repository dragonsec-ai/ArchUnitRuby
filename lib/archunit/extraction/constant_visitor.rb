# frozen_string_literal: true

require 'prism'
require_relative 'literal_constant_lookup'
require_relative 'rails_association_calls'
require_relative 'reference_text'
require_relative '../common/extraction/source_column'
require_relative 'static_constant_name'

module ArchUnit
  module Extraction
    # Collects declarations and uses with Ruby's lexical (not textual path) nesting.
    # rubocop:disable-next Metrics/ClassLength -- One visitor owns the state of a single AST walk.
    class ConstantVisitor < Prism::Visitor
      include StaticConstantName
      include LiteralConstantLookup

      Definition = Data.define(:name, :line_number, :class_declaration)
      Reference = Data.define(
        :name, :nesting, :inherited_scope, :line_number, :end_line, :column, :text
      )

      attr_reader :definitions, :references, :inherited_namespaces, :associations

      # @param literal_lookups [Boolean] also read Object.const_get('Name') and
      #   'Name'.constantize as references (extended dependencies)
      def initialize(namespace_names: nil, rails_associations: false, comments: [],
                     literal_lookups: false)
        super()
        @namespace_names = namespace_names
        @comments = comments
        @literal_lookups = literal_lookups
        @definitions = []
        @references = []
        @nesting = []
        @inherited_namespaces = []
        @associations = RailsAssociationCalls.new(comments) if rails_associations
      end

      def visit_class_node(node)
        visit_namespace_receiver(node.constant_path)
        visit(node.superclass)
        visit_namespace(node, inherited: !node.superclass.nil?)
      end

      def visit_module_node(node)
        visit_namespace_receiver(node.constant_path)
        visit_namespace(node, inherited: false)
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
        if %i[include prepend extend const_set remove_const autoload].include?(node.name) &&
           !@nesting.empty?
          @inherited_namespaces << @nesting.first
        end
        lookup = literal_lookup_name(node) if @literal_lookups
        record_reference(lookup, node) if lookup
        super
      end

      def visit_singleton_class_node(node)
        visit(node.expression)
        previous = @dynamic_scope
        @dynamic_scope = true
        visit(node.body)
      ensure
        @dynamic_scope = previous
      end

      private

      def visit_namespace_receiver(path)
        # Only the owner is read; the final name is being declared, not referenced.
        visit(path.parent) if path.is_a?(Prism::ConstantPathNode) && static_name(path)
      end

      def visit_namespace(node, inherited:)
        name = static_name(node.constant_path)
        return unless name

        full_name = declaration_name(name)
        record_namespace(node, full_name, inherited)
        previous = @nesting
        @nesting = [full_name, *previous]
        visit(node.body)
      ensure
        @nesting = previous if previous
      end

      def record_namespace(node, full_name, inherited)
        define_constant(full_name, node.constant_path, class_declaration: node.is_a?(Prism::ClassNode))
        @inherited_namespaces << full_name if inherited
        return unless @associations && inherited && !@dynamic_scope

        @associations.collect(full_name, static_name(node.superclass), node.body)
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

      def define_constant(name, node, class_declaration: false)
        return if @dynamic_scope

        line_number = node.location.start_line
        @definitions << Definition.new(name:, line_number:, class_declaration:)
      end

      def record_reference(name, node)
        return if @dynamic_scope && !name.start_with?('::')

        location = node.location
        @references << Reference.new(
          name:, nesting: @nesting.dup.freeze, inherited_scope: @nesting.first,
          line_number: location.start_line, end_line: location.end_line,
          column: Common::Extraction::SourceColumn.of(location),
          text: ReferenceText.of(location, @comments)
        )
      end
    end
    private_constant :ConstantVisitor
  end
end
