# frozen_string_literal: true

require_relative 'rails_association_options'

module ArchUnit
  module Extraction
    # Collects Active Record-style class-body calls, including those inside `with_options`, without
    # walking into other receivers. Whether the class is a model is decided later, from ancestry.
    class RailsAssociationCalls
      MACROS = %i[belongs_to has_one has_many has_and_belongs_to_many].freeze
      Site = Data.define(:model, :name, :line_number, :end_line, :inferred)
      private_constant :MACROS, :Site

      attr_reader :sites

      def initialize
        @sites = []
      end

      def collect(model, body)
        collect_statements(model, body, {}) if body.is_a?(Prism::StatementsNode)
      end

      private

      def collect_statements(model, body, inherited)
        body.body.each do |statement|
          if macro_call?(statement)
            @sites << site(model, statement, inherited)
          elsif (options = option_scope(statement, inherited))
            collect_statements(model, statement.block.body, options)
          end
        end
      end

      def macro_call?(node)
        return false unless node.is_a?(Prism::CallNode) && MACROS.include?(node.name)

        !node.safe_navigation? && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))
      end

      # `with_options class_name: 'Account' do ... end` merges its literal options into the calls
      # inside. A block with parameters receives the options object instead, so it is skipped.
      def option_scope(node, inherited)
        return unless with_options_call?(node) && plain_block?(node.block)

        options = RailsAssociationOptions.scope_options(node.arguments&.arguments || [])
        inherited.merge(options) if options
      end

      def with_options_call?(node)
        node.is_a?(Prism::CallNode) && node.name == :with_options && node.receiver.nil?
      end

      def plain_block?(block)
        block.is_a?(Prism::BlockNode) && block.parameters.nil? &&
          block.body.is_a?(Prism::StatementsNode)
      end

      # Evidence spans the call through its class_name literal, or the whole call when the name is
      # inferred or comes from an enclosing with_options.
      def site(model, node, inherited)
        name, literal = RailsAssociationOptions.target(node, inherited)
        inside = literal && literal.location.start_offset > node.location.start_offset
        Site.new(model:, name:, line_number: node.message_loc.start_line,
                 end_line: (inside ? literal : node).location.end_line,
                 inferred: !name.nil? && literal.nil?)
      end
    end
    private_constant :RailsAssociationCalls
  end
end
