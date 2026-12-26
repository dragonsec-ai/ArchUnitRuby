# frozen_string_literal: true

RSpec.describe ArchUnit::Common::Projection::Cycles::ShortestCycles do
  def adjacency(pairs)
    pairs.each_with_object(Hash.new { |hash, vertex| hash[vertex] = [] }) do |(from, to), result|
      result[from] << to
      result[to]
    end
  end

  it 'finds no cycle in acyclic, disconnected or self-only graphs' do
    [[], [[0, 1], [1, 2]], [[0, 1], [2, 3]], [[0, 0]]].each do |pairs|
      expect(described_class.call(adjacency(pairs))).to eq([])
    end
  end

  it 'finds a cycle of two once, starting at its lowest vertex' do
    expect(described_class.call(adjacency([[1, 0], [0, 1]]))).to eq([[0, 1]])
  end

  it 'lists the shortest cycle through each vertex, each once, shortest first' do
    # The graph of Johnson's paper has five simple cycles.
    pairs = [[1, 2], [1, 5], [2, 3], [3, 1], [3, 2], [3, 4], [3, 6], [4, 5], [5, 2], [6, 4]]

    # Through 1: 1-2-3; 2 and 3: 2-3; 4: 2-3-4-5; 5: 1-5-2-3; 6: 2-3-6-4-5.
    expect(described_class.call(adjacency(pairs))).to eq(
      [[2, 3], [1, 2, 3], [1, 5, 2, 3], [2, 3, 4, 5], [2, 3, 6, 4, 5]]
    )
  end

  it 'passes through every vertex that is on a cycle, and only through those' do
    pairs = [[1, 2], [1, 5], [2, 3], [3, 1], [3, 2], [3, 4], [3, 6], [4, 5], [5, 2], [6, 4],
             [7, 1], [6, 6]]

    vertices = described_class.call(adjacency(pairs)).flatten.uniq.sort

    expect(vertices).to eq([1, 2, 3, 4, 5, 6])
  end

  it 'handles separate groups of cycles' do
    pairs = [[0, 1], [1, 0], [2, 3], [3, 4], [4, 2]]

    expect(described_class.call(adjacency(pairs))).to eq([[0, 1], [2, 3, 4]])
  end

  it 'stays small where the number of simple cycles explodes' do
    # A barrel (0) loads twelve files that load the barrel and each other: far more than a
    # million simple cycles. Each file's shortest cycle is the load of its own barrel.
    files = (1..12).to_a
    pairs = files.flat_map { |file| [[0, file], [file, 0]] } + files.permutation(2).to_a

    expect(described_class.call(adjacency(pairs))).to eq(files.map { |file| [0, file] })
  end

  it 'handles a long cycle and returns frozen values' do
    length = 1_000
    cycles = described_class.call(adjacency(Array.new(length) { |i| [i, (i + 1) % length] }))

    expect(cycles).to eq([(0...length).to_a])
    expect(cycles).to be_frozen
    expect(cycles).to all(be_frozen)
  end
end
