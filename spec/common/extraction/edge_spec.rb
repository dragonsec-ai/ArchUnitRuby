# frozen_string_literal: true

RSpec.describe ArchUnit::Common::Extraction::Edge do
  subject(:edge) do
    described_class.new(
      source: 'lib/source.rb',
      target: 'lib/target.rb',
      external: false,
      import_kinds: %i[require require_relative require]
    )
  end

  it 'carries immutable dependency data' do
    expect(edge).to have_attributes(
      source: 'lib/source.rb',
      target: 'lib/target.rb',
      external: false,
      import_kinds: %i[require require_relative]
    )
    expect(edge).to be_frozen
    expect(edge.source).to be_frozen
    expect(edge.target).to be_frozen
    expect(edge.import_kinds).to be_frozen
  end

  it 'protects itself from mutations to constructor values' do
    source = +'lib/source.rb'
    kinds = [:require]
    value = described_class.new(
      source:,
      target: 'lib/target.rb',
      external: false,
      import_kinds: kinds
    )

    source << '.changed'
    kinds << :load

    expect(value.source).to eq('lib/source.rb')
    expect(value.import_kinds).to eq([:require])
  end

  it 'normalizes identifier separators' do
    value = described_class.new(
      source: 'lib\\source.rb',
      target: 'lib\\nested/target.rb',
      external: false
    )

    expect(value.source).to eq('lib/source.rb')
    expect(value.target).to eq('lib/nested/target.rb')
  end

  it 'uses no import kinds for a self-edge by default' do
    value = described_class.new(source: 'lib/a.rb', target: 'lib/a.rb', external: false)

    expect(value.import_kinds).to be_empty
    expect(value.import_kinds).to be_frozen
  end

  it 'keeps import locations for messages outside equality, hash and to_h' do
    location = ArchUnit::DependencyEvidence.new(
      source: 'lib/source.rb', kind: :require, name: 'target', line_number: 1
    )
    located = described_class.new(
      source: 'lib/source.rb', target: 'lib/target.rb', external: false,
      import_kinds: %i[require require_relative], import_locations: [location, location]
    )

    expect(located).to eq(edge)
    expect(located.hash).to eq(edge.hash)
    expect(located.to_h).to eq(edge.to_h)
    expect(located.import_locations).to eq([location])
    expect(located.import_locations).to be_frozen
    expect(edge.import_locations).to eq([])
    expect(located.with(external: true).import_locations).to eq([location])
    expect(Marshal.load(Marshal.dump(located)).import_locations).to eq([location])
    expect do
      described_class.new(source: 'a.rb', target: 'b.rb', external: false, import_locations: ['x'])
    end.to raise_error(ArgumentError, 'import_locations must contain DependencyEvidence values')
  end

  it 'rejects unknown import kinds' do
    expect do
      described_class.new(
        source: 'lib/a.rb',
        target: 'lib/b.rb',
        external: false,
        import_kinds: [:dynamic]
      )
    end.to raise_error(ArgumentError, 'unknown import kinds: :dynamic')
  end

  it 'requires non-empty identifiers and a boolean external flag' do
    expect do
      described_class.new(source: '', target: 'lib/b.rb', external: false)
    end.to raise_error(ArgumentError, 'source must be a non-empty String')

    expect do
      described_class.new(source: 'lib/a.rb', target: 'lib/b.rb', external: nil)
    end.to raise_error(ArgumentError, 'external must be true or false')
  end
end
