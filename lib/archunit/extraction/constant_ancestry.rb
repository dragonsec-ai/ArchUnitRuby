# frozen_string_literal: true

require_relative 'lexical_scope'

module ArchUnit
  module Extraction
    # The project-declared superclasses and mixins of each scope, for the step of Ruby's constant
    # lookup that searches the ancestors of the innermost scope. Ancestors defined outside the
    # project (Rails base classes, gems) are invisible, so lookup continues at the top level, as
    # packwerk does.
    class ConstantAncestry
      MAX_ANCESTORS = 64
      private_constant :MAX_ANCESTORS

      # @param ancestors [Array<ConstantScopeCalls::Ancestor>]
      # @param namespaces [Set<String>]
      def initialize(ancestors, namespaces)
        @written = ancestors.group_by(&:owner)
        @namespaces = namespaces
        @resolved = {}
      end

      # @return [Boolean] whether a project-declared ancestor chain of scope reaches one of names
      def reaches?(scope, names)
        each_ancestor(scope) { |ancestor| return true if names.include?(ancestor) }
        false
      end

      # @return [String, nil] the nearest ancestor of scope that declares head
      def declaring_ancestor(scope, head)
        return unless @written.key?(scope)

        each_ancestor(scope) do |ancestor|
          return ancestor if @namespaces.include?("#{ancestor}::#{head}")
        end
        nil
      end

      private

      def each_ancestor(scope)
        visited = Set[scope]
        queue = resolved(scope).dup
        until queue.empty? || visited.length > MAX_ANCESTORS
          ancestor = queue.shift
          next unless visited.add?(ancestor)

          yield ancestor
          queue.concat(resolved(ancestor))
        end
      end

      def resolved(scope)
        @resolved[scope] ||= @written.fetch(scope, []).map do |ancestor|
          name = ancestor.name
          next name.delete_prefix('::') if name.start_with?('::')

          LexicalScope.resolve(name, ancestor.nesting, @namespaces) || name
        end.uniq.freeze
      end
    end
    private_constant :ConstantAncestry
  end
end
