# frozen_string_literal: true

RSpec.describe ArchUnit::Common::FluentApi::RuleDescription do
  let(:phrases) { ArchUnit::Common::FluentApi::RulePhrases }
  let(:factory) { ArchUnit::Common::RegexFactory }

  it 'owns a frozen sentence and unique glob and regular expression pairs' do
    sentence = +'files should have no cycles'
    value = described_class.new(sentence:, compiled_patterns: [['*.rb', /a/], ['*.rb', /a/]])
    sentence.replace('changed')

    expect(value.sentence).to eq('files should have no cycles').and be_frozen
    expect(value.compiled_patterns).to eq([['*.rb', /a/]]).and be_frozen
    expect(described_class.new(sentence: 'x').compiled_patterns).to eq([])
  end

  it 'reads only a well-formed description from a Checkable and never raises' do
    described = described_class.new(sentence: 'files should pass')
    checkable = ->(&hook) { Class.new { define_method(:archunit_rule_description, &hook) }.new }

    expect(described_class.of(checkable.call { described })).to equal(described)
    expect(described_class.of(Object.new)).to be_nil
    expect(described_class.of(checkable.call { 'files should pass' })).to be_nil
    expect(described_class.of(checkable.call { raise 'broken' })).to be_nil
  end

  it 'rejects a blank sentence and malformed compiled pairs' do
    ['', '  ', nil, :rule].each do |sentence|
      expect { described_class.new(sentence:) }.to raise_error(ArgumentError, /sentence/)
    end
    [[['*.rb']], [[/a/, '*.rb']], [['*.rb', /a/, :extra]]].each do |compiled_patterns|
      expect { described_class.new(sentence: 'x', compiled_patterns:) }
        .to raise_error(ArgumentError, /compiled_patterns/)
    end
  end

  it 'quotes patterns as written, with exclusions once, and literal regular expressions' do
    folder = factory.folder_matcher('app/**', except: ['legacy.rb', 'app/old/**'])
    regexp = factory.filename_matcher(/_job\.rb\z/)
    unwritten = ArchUnit::Common::Filter.new(regexp: /\Alib/, target: :path)

    expect(phrases.selector(folder)).to eq("in folder 'app/**' except 'legacy.rb', 'app/old/**'")
    expect(phrases.selector(regexp)).to eq('with name /_job\.rb\z/')
    expect(phrases.selector(factory.exact_file_matcher('lib/a.rb'))).to eq("in file 'lib/a.rb'")
    expect(phrases.written(unwritten)).to eq('/\Alib/')
    expect(phrases.subject('files', [])).to eq('files')
    expect([[], ['a'], %w[a b], %w[a b c]].map { |items| phrases.list(items, 'or') })
      .to eq(['', 'a', 'a or b', 'a, b or c'])
  end

  it 'compiles globs and their exclusions but not regular expressions or literal paths' do
    filters = [
      factory.folder_matcher('app/**', except: ['*_spec.rb']), factory.path_matcher('lib/a.rb'),
      factory.filename_matcher(/_job\.rb\z/), factory.exact_file_matcher('lib/b[1].rb')
    ]

    expect(phrases.description('files should pass', filters).compiled_patterns.map(&:first))
      .to eq(['app/**', '*_spec.rb'])
  end
end
