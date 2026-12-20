# frozen_string_literal: true

require_relative '../common/identifier_text'

module ArchUnit
  module Testing
    # One line per offending reference: "path:line:column -> target   reference as written".
    # Edges without a recorded location print "source -> target"; no position is ever invented.
    module DependencyLocationFormatter
      private

      # @param dependency [Common::Projection::ProjectedEdge]
      # @return [Array<String>]
      def location_lines(dependency)
        dependency.cumulated_edges.flat_map { |edge| edge_location_lines(edge) }
      end

      # "label -> label" followed by the indented reference lines of an aggregated edge.
      def aggregated_location_lines(heading, dependency)
        [heading, *location_lines(dependency).map { |line| "  #{line}" }]
      end

      def edge_location_lines(edge)
        target = printable(edge.target)
        references = recorded_references(edge)
        return ["#{printable(edge.source)} -> #{target}"] if references.empty?

        references.sort_by { |evidence| [evidence.line_number, evidence.column || 0] }
                  .map { |evidence| evidence_line(evidence, target) }
      end

      # Import-only analysis keeps `evidence` empty and records the import calls separately.
      def recorded_references(edge)
        edge.evidence.empty? ? edge.import_locations : edge.evidence
      end

      def evidence_line(evidence, target)
        position = [printable(evidence.source), evidence.line_number, evidence.column]
        line = "#{position.compact.join(':')} -> #{target}"
        evidence.text ? "#{line}   #{printable(evidence.text).gsub(/\s*\R\s*/, ' ')}" : line
      end

      # UTF-8 whatever the source file's encoding, so that names and references written in
      # different encodings can share one line.
      def printable(text)
        text = Common::IdentifierText.utf8(text)
        text.valid_encoding? ? text : text.dump
      end
    end
  end
end
