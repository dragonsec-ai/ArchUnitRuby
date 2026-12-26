# frozen_string_literal: true

require 'prism'
require_relative 'static_constant_name'

module ArchUnit
  module Extraction
    # Reflective lookups that name one constant literally: Object.const_get('Db::Store'),
    # Db.const_get(:Store) and 'Db::Store'.constantize. Computed names stay invisible, and so
    # do receiverless or self lookups, whose meaning depends on the runtime self.
    module LiteralConstantLookup
      include StaticConstantName

      CONSTANT_PATH = /\A(?:::)?[A-Z]\w*(?:::[A-Z]\w*)*\z/
      CONSTANTIZE = %i[constantize safe_constantize].freeze
      OBJECT_FALLBACK_RECEIVERS = %w[Module Kernel].freeze
      private_constant :CONSTANT_PATH, :CONSTANTIZE, :OBJECT_FALLBACK_RECEIVERS

      private

      # @return [String, nil] the looked-up constant as a reference name
      def literal_lookup_name(node)
        return const_get_name(node) if node.name == :const_get

        constantize_name(node) if CONSTANTIZE.include?(node.name)
      end

      def const_get_name(node)
        owner = static_name(node.receiver)
        arguments = node.arguments&.arguments || []
        return unless owner && (1..2).cover?(arguments.length)

        name = literal_constant(arguments.first)
        name && const_get_scope(owner, name, arguments[1])
      end

      def const_get_scope(owner, name, inheritance)
        case inheritance
        when nil, Prism::TrueNode then scoped_name(owner, name, inherit: true)
        when Prism::FalseNode then scoped_name(owner, name, inherit: false)
        end
      end

      # Module and Kernel only fall back to Object when inheritance is enabled.
      def scoped_name(owner, name, inherit:)
        if name.start_with?('::') || root_receiver?(owner, inherit:)
          return "::#{name.delete_prefix('::')}"
        end

        "#{owner}::#{name}"
      end

      def root_receiver?(owner, inherit:)
        receiver = owner.delete_prefix('::')
        receiver == 'Object' || (inherit && OBJECT_FALLBACK_RECEIVERS.include?(receiver))
      end

      # ActiveSupport resolves constantize from Object, so the name is absolute.
      def constantize_name(node)
        return unless node.receiver.is_a?(Prism::StringNode) && node.arguments.nil?

        name = literal_constant(node.receiver)
        "::#{name.delete_prefix('::')}" if name
      end

      def literal_constant(node)
        return unless node.is_a?(Prism::StringNode) || node.is_a?(Prism::SymbolNode)

        name = node.unescaped
        name if name.valid_encoding? && name.match?(CONSTANT_PATH)
      end
    end
    private_constant :LiteralConstantLookup
  end
end
