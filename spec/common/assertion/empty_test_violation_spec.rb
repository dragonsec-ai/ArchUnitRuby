# frozen_string_literal: true

RSpec.describe ArchUnit::Common::Assertion::EmptyTestViolation do
  let(:filter) { ArchUnit::Common::RegexFactory.path_matcher('lib/**/*.rb') }

  it 'is a data-only violation describing unmatched filters' do
    violation = described_class.new(filters: [filter])

    expect(violation).to be_a(ArchUnit::Common::Assertion::Violation)
    expect(violation.filters).to eq([filter])
    expect(violation.is_negated).to be(false)
    expect(violation).not_to be_negated
    expect(violation).not_to respond_to(:message)
  end

  it 'is deeply immutable against changes to its filter collection' do
    filters = [filter]
    violation = described_class.new(filters:, is_negated: true)

    filters.clear

    expect(violation).to be_frozen
    expect(violation.filters).to be_frozen
    expect(violation.filters).to eq([filter])
    expect(violation).to be_negated
  end

  it 'supports an empty filter list for an unfiltered empty project' do
    expect(described_class.new(filters: []).filters).to be_empty
  end

  it 'compares by its violation data' do
    left = described_class.new(filters: [filter], is_negated: true)
    right = described_class.new(filters: [filter], is_negated: true)

    expect(left).to eq(right)
    expect(left.hash).to eq(right.hash)
  end

  it 'names whether the empty selection holds files or classes' do
    files = described_class.new(filters: [filter])
    classes = described_class.new(filters: [filter], subject_kind: :class)

    expect(files.subject_kind).to eq(:file)
    expect(classes.subject_kind).to eq(:class)
    expect(classes).not_to eq(files)
    expect(classes.hash).not_to eq(files.hash)
  end

  it 'records whether matching one of its filters is enough' do
    narrowing = described_class.new(filters: [filter])
    alternatives = described_class.new(filters: [filter], alternatives: true)

    expect(narrowing).not_to be_alternatives
    expect(alternatives).to be_alternatives
    expect(alternatives).not_to eq(narrowing)
    expect(alternatives.hash).not_to eq(narrowing.hash)
    expect { described_class.new(filters: [], alternatives: 'yes') }
      .to raise_error(ArgumentError, 'alternatives must be true or false')
  end

  it 'validates its filters, mood flag, and subject kind' do
    expect { described_class.new(filters: ['lib/**/*.rb']) }
      .to raise_error(ArgumentError, 'filters must be an Array of Filter values')
    expect { described_class.new(filters: [], is_negated: nil) }
      .to raise_error(ArgumentError, 'is_negated must be true or false')
    expect { described_class.new(filters: [], subject_kind: :method) }
      .to raise_error(ArgumentError, 'subject_kind must be one of: file, class')
  end

  it 'is exposed from the gem public surface' do
    expect(ArchUnit::EmptyTestViolation).to equal(described_class)
  end
end
