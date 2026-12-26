# frozen_string_literal: true

RSpec.describe ArchUnit::Common::Projection, 'cycle witness and shortest cycle cross-check' do
  # Independent transitive closure: vertices in a cyclic group can reach each
  # other via nonempty paths. Do not use the SCC or cycle enumeration code here.
  def cyclic_groups(size, pairs)
    reached = Array.new(size) { Array.new(size, false) }
    pairs.each { |from, to| reached[from][to] = true }
    size.times { |via| close_paths(reached, via) }
    groups(reached)
  end

  def close_paths(reached, via)
    reached.each do |row|
      next unless row[via]

      reached.fetch(via).each_with_index { |route, target| row[target] ||= route }
    end
  end

  def groups(reached)
    reached.each_index.filter_map do |vertex|
      next unless reached[vertex][vertex]

      group = reached.each_index.select { |other| reached[vertex][other] && reached[other][vertex] }
      group if group.first == vertex
    end
  end

  def small_graphs
    pairs = (0...3).to_a.permutation(2).to_a
    (0...(1 << pairs.size)).map do |mask|
      [3, pairs.each_with_index.filter_map { |pair, index| pair if mask[index] == 1 }]
    end
  end

  def larger_graphs
    random = Random.new(120)
    Array.new(200) do |index|
      size = random.rand(3..8)
      density = ((index % 7) + 1) / 8.0
      [size, (0...size).to_a.permutation(2).select { random.rand < density }]
    end
  end

  def project(pairs)
    pairs.map do |from, to|
      source = from.to_s
      target = to.to_s
      edge = ArchUnit::Edge.new(source:, target:, external: false, import_kinds: [:require])
      ArchUnit::ProjectedEdge.new(
        source_label: source, target_label: target, cumulated_edges: [edge]
      )
    end
  end

  it 'returns one valid, stable witness per cyclic group without changing the decision' do
    (small_graphs + larger_graphs).each_with_index do |(size, pairs), index|
      input = project(pairs)
      witnesses = described_class.project_cycle_witnesses(input)
      expected = cyclic_groups(size, pairs)
      expect(witnesses.size).to eq(expected.size), "cyclic group count for sample #{index}"
      expect(witnesses.empty?).to eq(described_class.project_cycles(input).empty?),
                                  "exhaustive decision for sample #{index}"
      expect(witnesses).to eq(described_class.project_cycle_witnesses(input.reverse)),
                           "stable order for sample #{index}"
      groups = witnesses.map do |cycle|
        sources = cycle.map { |edge| edge.source_label.to_i }
        targets = cycle.map { |edge| edge.target_label.to_i }
        expect(targets).to eq(sources.rotate), "closed path for sample #{index}"
        expect(pairs).to include(*sources.zip(targets))
        expected.find { |group| (sources - group).empty? }
      end
      expect(groups).to match_array(expected), "group coverage for sample #{index}"
    end
  end

  def starting_at_lowest(path)
    path.rotate(path.index(path.min))
  end

  it 'lists a shortest cycle through every vertex on a cycle, each one also an exhaustive cycle' do
    (small_graphs + larger_graphs).each_with_index do |(size, pairs), index|
      input = project(pairs)
      shortest = described_class.project_shortest_cycles(input)
      expect(shortest).to eq(described_class.project_shortest_cycles(input.reverse)),
                          "stable order for sample #{index}"
      paths = shortest.map { |cycle| cycle.map(&:source_label) }
      all = described_class.project_cycles(input).map { |cycle| cycle.map(&:source_label) }
      expect(paths - all.map { |path| starting_at_lowest(path) }).to eq([]),
                                                                     "subset for sample #{index}"
      on_cycles = cyclic_groups(size, pairs).flatten.map(&:to_s)
      expect(paths.flatten.uniq).to match_array(on_cycles), "coverage for sample #{index}"
      on_cycles.each do |vertex|
        expect(paths.select { |path| path.include?(vertex) }.map(&:length).min)
          .to eq(all.select { |path| path.include?(vertex) }.map(&:length).min),
              "shortest cycle through #{vertex} for sample #{index}"
      end
    end
  end
end
