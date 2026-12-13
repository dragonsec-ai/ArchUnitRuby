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
      ROOT_RECEIVERS = %w[Object Module Kernel].freeze
      private_constant :CONSTANT_PATH, :CONSTANTIZE, :ROOT_RECEIVERS

      private

      # @return [String, nil] the looked-up constant as a reference name
      def literal_lookup_name(node)
        return const_get_name(node) if node.name == :const_get

        constantize_name(node) if CONSTANTIZE.include?(node.name)
      end

      def const_get_name(node)
        owner = static_name(node.receiver) if node.receiver
        arguments = node.arguments&.arguments || []
        name = literal_constant(arguments.first) if owner && [1, 2].include?(arguments.length)
        name && scoped_name(owner, name)
      end

      # Object, Module, Kernel and a leading :: look the name up from the top level; any other
      # constant receiver reads like the code `Receiver::Name`.
      def scoped_name(owner, name)
        if name.start_with?('::') || ROOT_RECEIVERS.include?(owner.delete_prefix('::'))
          return "::#{name.delete_prefix('::')}"
        end

        "#{owner}::#{name}"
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
