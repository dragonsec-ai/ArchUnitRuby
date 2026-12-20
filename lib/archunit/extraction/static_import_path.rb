# frozen_string_literal: true

require 'pathname'
require 'prism'
require_relative 'import_source_policy'

module ArchUnit
  module Extraction
    # Folds a small AST whitelist; never invokes methods/receivers from project source.
    class StaticImportPath
      MAX_DEPTH = 12
      MAX_BYTES = 16_384
      private_constant :MAX_DEPTH, :MAX_BYTES

      # @param extended_dependencies [Boolean] also fold interpolated strings and File.join
      def initialize(source_path:, syntax_tree: nil, source_policy: nil,
                     extended_dependencies: false)
        @source_path = source_path&.to_s
        @policy = source_policy || ImportSourcePolicy.new(syntax_tree)
        @extended = extended_dependencies
      end

      def resolve(node, depth = 0)
        return unless node && @source_path && depth <= MAX_DEPTH

        value = resolve_node(node, depth)
        value if valid_value?(value)
      rescue ArgumentError, Encoding::CompatibilityError
        nil
      end

      private

      attr_reader :policy

      def resolve_node(node, depth)
        case node
        when Prism::StringNode then node.unescaped
        when Prism::SourceFileNode then @source_path
        when Prism::CallNode then resolve_call(node, depth)
        when Prism::InterpolatedStringNode then interpolate(node, depth) if @extended
        end
      end

      # "#{__dir__}/x": interpolating a String does not dispatch, so only the parts need folding.
      def interpolate(node, depth)
        values = node.parts.map { |part| interpolated_part(part, depth) }
        values.join unless values.any?(&:nil?)
      end

      def interpolated_part(part, depth)
        case part
        when Prism::StringNode then part.unescaped
        when Prism::EmbeddedStatementsNode
          statements = part.statements&.body || []
          resolve(statements.first, depth + 1) if statements.length == 1
        end
      end

      def valid_value?(value)
        value.is_a?(String) && value.bytesize <= MAX_BYTES && !value.include?("\0")
      end

      def resolve_call(node, depth)
        return if node.block || node.safe_navigation?

        arguments = node.arguments&.arguments || []
        return directory(node, arguments) if node.name == :__dir__
        return concatenate(node, arguments, depth) if node.name == :+

        resolve_file_call(node, arguments, depth)
      end

      def resolve_file_call(node, arguments, depth)
        return unless file_receiver?(node.receiver) && policy.allowed?(:file_calls)

        values = arguments.map { |argument| resolve(argument, depth + 1) }
        return if values.any?(&:nil?)

        file_call(node.name, values)
      end

      def directory(node, arguments)
        return unless node.receiver.nil? && arguments.empty? && policy.allowed?(:directory_calls)

        @directory ||= File.dirname(File.realpath(@source_path))
      end

      def concatenate(node, arguments, depth)
        return unless arguments.length == 1 && policy.allowed?(:string_addition)

        left = resolve(node.receiver, depth + 1)
        right = resolve(arguments.first, depth + 1)
        "#{left}#{right}" if left && right
      end

      def file_receiver?(node)
        return node.name == :File if node.is_a?(Prism::ConstantReadNode)

        node.is_a?(Prism::ConstantPathNode) && node.parent.nil? && node.name == :File
      end

      def file_call(name, values)
        case name
        when :dirname
          File.dirname(values.first) if values.length == 1 && absolute?(values.first)
        when :expand_path
          expand_path(values)
        when :join
          File.join(*values) if @extended
        end
      end

      def expand_path(values)
        return unless [1, 2].include?(values.length)
        return unless values.all? { |value| deterministic?(value) }
        return unless absolute?(values.length == 2 ? values.last : values.first)

        File.expand_path(*values)
      end

      def absolute?(value)
        Pathname.new(value).absolute?
      end

      def deterministic?(value)
        !value.start_with?('~') && !value.match?(%r{\A[a-z]:(?![/\\])}i)
      end
    end
    private_constant :StaticImportPath
  end
end
