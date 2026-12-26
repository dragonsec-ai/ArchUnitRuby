# frozen_string_literal: true

require 'prism'
require_relative '../common/extraction/import_kind'
require_relative 'load_arguments'

module ArchUnit
  module Extraction
    # Matches supported syntax, separating explicit framework vocabulary from default Ruby calls.
    class ImportCalls
      KINDS = {
        require: Common::Extraction::ImportKind::REQUIRE,
        require_relative: Common::Extraction::ImportKind::REQUIRE_RELATIVE,
        autoload: Common::Extraction::ImportKind::AUTOLOAD,
        load: Common::Extraction::ImportKind::LOAD,
        require_dependency: Common::Extraction::ImportKind::REQUIRE_DEPENDENCY
      }.freeze
      # Literal dispatch such as Kernel.send(:require, 'x') is the same import as require 'x';
      # it is recognized with extended dependencies only.
      SEND_METHODS = %i[send public_send __send__].freeze
      SENT_KINDS = %i[require require_relative load].freeze
      private_constant :KINDS, :SEND_METHODS, :SENT_KINDS

      def initialize(rails_imports:, source_policy:, extended_dependencies: false)
        unless [true, false].include?(rails_imports)
          raise ArgumentError, 'rails_imports must be true or false'
        end

        @rails_imports = rails_imports
        @source_policy = source_policy
        @literal_sends = extended_dependencies
      end

      def kind(node)
        value = KINDS[sent_name(node) || node.name]
        return unless value && enabled?(value) && supported_receiver?(node.receiver, value)

        value if argument(arguments(node), value)
      end

      # The import's own arguments, without the method name of a literal send.
      def arguments(node)
        values = node.arguments&.arguments || []
        sent_name(node) ? values.drop(1) : values
      end

      def path(arguments, kind)
        return if uncertain?(kind)
        if [Common::Extraction::ImportKind::LOAD,
            Common::Extraction::ImportKind::REQUIRE_DEPENDENCY].include?(kind)
          return LoadArguments.path(arguments)
        end

        argument(arguments, kind)
      end

      def uncertain?(kind)
        kind == Common::Extraction::ImportKind::REQUIRE_DEPENDENCY &&
          !@source_policy.allowed?(:rails_helpers)
      end

      private

      def sent_name(node)
        return unless literal_send?(node)

        name = node.arguments&.arguments&.first
        return unless name.is_a?(Prism::SymbolNode) || name.is_a?(Prism::StringNode)

        SENT_KINDS.find { |kind| kind.name == name.unescaped }
      end

      # These Kernel methods are private: a public_send without a receiver raises NoMethodError.
      def literal_send?(node)
        @literal_sends && SEND_METHODS.include?(node.name) &&
          !(node.name == :public_send && node.receiver.nil?)
      end

      def enabled?(kind)
        @rails_imports || kind != Common::Extraction::ImportKind::REQUIRE_DEPENDENCY
      end

      def argument(arguments, kind)
        case kind
        when Common::Extraction::ImportKind::AUTOLOAD
          arguments[1] if arguments.length == 2
        when Common::Extraction::ImportKind::LOAD, Common::Extraction::ImportKind::REQUIRE_DEPENDENCY
          variable_argument(arguments, kind)
        else
          arguments.first if arguments.length == 1
        end
      end

      def variable_argument(arguments, kind)
        limit = kind == Common::Extraction::ImportKind::LOAD ? 2 : 1
        arguments.first if LoadArguments.possible?(arguments, max: limit)
      end

      def supported_receiver?(receiver, kind)
        return true if receiver.nil?
        if kind == Common::Extraction::ImportKind::REQUIRE_DEPENDENCY
          return receiver.is_a?(Prism::SelfNode)
        end
        if kind == Common::Extraction::ImportKind::AUTOLOAD
          return receiver.is_a?(Prism::ConstantReadNode) || receiver.is_a?(Prism::ConstantPathNode)
        end

        kernel_receiver?(receiver)
      end

      def kernel_receiver?(receiver)
        return receiver.name == :Kernel if receiver.is_a?(Prism::ConstantReadNode)

        receiver.is_a?(Prism::ConstantPathNode) && receiver.parent.nil? && receiver.name == :Kernel
      end
    end
    private_constant :ImportCalls
  end
end
