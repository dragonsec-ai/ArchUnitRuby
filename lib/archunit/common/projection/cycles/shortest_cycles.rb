# frozen_string_literal: true

require_relative 'tarjan_scc'

module ArchUnit
  module Common
    module Projection
      module Cycles
        # For every vertex on a cycle, the shortest cycle through it: a breadth-first search
        # inside the vertex's strongly connected component, ignoring self-loops. A cycle that
        # several vertices share is listed once, starting at its lowest vertex; shorter cycles
        # come first.
        #
        # The number of simple cycles can grow exponentially, so listing all of them can take
        # very long and bury the few dependencies that cause them. These stay at most one per
        # vertex and still pass through every vertex that is on a cycle.
        class ShortestCycles
          def self.call(adjacency)
            new(adjacency).call
          end

          def initialize(adjacency)
            @adjacency = adjacency.to_h do |vertex, targets|
              [vertex, targets.reject { |target| target == vertex }.uniq.sort]
            end
          end

          def call
            cycles = TarjanScc.call(@adjacency).select { |component| component.length > 1 }
                              .flat_map { |component| component_cycles(component) }
            cycles.uniq.sort_by { |cycle| [cycle.length, cycle] }.map(&:freeze).freeze
          end

          private

          def component_cycles(component)
            members = component.to_set
            component.map do |vertex|
              cycle = shortest_cycle_through(vertex, members)
              cycle.rotate(cycle.index(cycle.min))
            end
          end

          # Every vertex of a component with more than one vertex lies on a cycle, so the search
          # always reaches a vertex with an edge back to the start.
          def shortest_cycle_through(start, members)
            parents = { start => nil }
            queue = [start]
            last = queue.each do |current|
              break current if @adjacency.fetch(current, []).include?(start)

              enqueue_neighbours(current, parents, queue, members)
            end
            path_to(last, parents)
          end

          def enqueue_neighbours(current, parents, queue, members)
            @adjacency.fetch(current, []).each do |neighbour|
              next if parents.key?(neighbour) || !members.include?(neighbour)

              parents[neighbour] = current
              queue << neighbour
            end
          end

          def path_to(last, parents)
            path = []
            vertex = last
            while vertex
              path << vertex
              vertex = parents.fetch(vertex)
            end
            path.reverse
          end
        end
      end
    end
  end
end
