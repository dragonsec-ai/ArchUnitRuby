# frozen_string_literal: true

RSpec.describe ArchUnit::Testing::ResultFactory do
  it 'returns an immutable passing result for an empty violation list' do
    result = described_class.from_violations([], color: false)

    expect(result).to have_attributes(
      passed?: true,
      failed?: false,
      message: 'No architecture violations found.'
    )
    expect(result).to be_frozen
    expect(result.message).to be_frozen
  end

  it 'numbers every formatted violation with correct singular grammar' do
    violation = ArchUnit::EmptyTestViolation.new(filters: [])
    result = described_class.from_violations([violation], color: false)

    expect(result).to be_failed
    expect(result.message).to start_with('Found 1 architecture violation:')
    expect(result.message).to include(
      '  1. Empty test: this rule found no files to check, so it checks nothing.',
      "\n     This check is deliberate: a rule that selects no files always passes"
    )
  end

  it 'preserves order and uses plural grammar for several violations' do
    first = ArchUnit::EmptyTestViolation.new(filters: [])
    second = ArchUnit::Violation.new
    message = described_class.from_violations([first, second], color: false).message

    expect(message).to start_with('Found 2 architecture violations:')
    expect(message.index('1. Empty test')).to be < message.index('2. Architecture violation')
  end

  it 'aligns continuation lines under the text after two-digit numbers' do
    violations = Array.new(10) { ArchUnit::Violation.new }
    message = described_class.from_violations(violations, color: false).message

    expect(message).to include(
      "  10. Architecture violation (ArchUnit::Common::Assertion::Violation)\n      " \
      'It has no printable fields.'
    )
  end

  it 'prints the closing note once, after all violations, unless every one is an empty test' do
    empty = ArchUnit::EmptyTestViolation.new(filters: [])
    mixed = described_class.from_violations([ArchUnit::Violation.new, empty], color: false)
    only_empty = described_class.from_violations([empty, empty], color: false)

    expect(mixed.message).to end_with(
      "\n\n#{ArchUnit::Testing::FailureFormatter::CLOSING_NOTE}"
    )
    expect(mixed.message.scan('Architecture rules record').length).to eq(1)
    expect(only_empty.message).not_to include('Architecture rules record')
  end

  it 'states the rule, its reason and compiled globs before the violations' do
    description = ArchUnit::Common::FluentApi::RuleDescription.new(
      sentence: "files in folder 'app/**' should have no cycles",
      compiled_patterns: [['app/**', %r{\Aapp(?:/.*)?\z}], ['*.rb', %r{\A[^/]*\.rb\z}]]
    )
    message = described_class.from_violations(
      [ArchUnit::Violation.new], color: false, rationale: ' keep layers acyclic ', description:
    ).message

    expect(message).to eq(<<~TEXT.chomp)
      Found 1 architecture violation:

        Rule:     files in folder 'app/**' should have no cycles
        Because:  keep layers acyclic
        Compiled: 'app/**' = /\\Aapp(?:\\/.*)?\\z/
                  '*.rb' = /\\A[^\\/]*\\.rb\\z/

        1. Architecture violation (ArchUnit::Common::Assertion::Violation)
           It has no printable fields.

      #{ArchUnit::Testing::FailureFormatter::CLOSING_NOTE}
    TEXT
  end

  it 'colours the header labels, sentence, compiled block and closing note' do
    description = ArchUnit::Common::FluentApi::RuleDescription.new(
      sentence: 'files should have no cycles', compiled_patterns: [['*.rb', /x/]]
    )
    message = described_class.from_violations(
      [ArchUnit::Violation.new], color: true, rationale: 'why', description:
    ).message

    expect(message).to include(
      "\e[2mRule:     \e[0m\e[1mfiles should have no cycles\e[0m",
      "\e[2mBecause:  \e[0mwhy", "\e[2mCompiled: '*.rb' = /x/\e[0m",
      "\e[2m#{ArchUnit::Testing::FailureFormatter::CLOSING_NOTE}\e[0m"
    )
  end

  it 'optionally adds ANSI colour without changing the prose' do
    violation = ArchUnit::EmptyTestViolation.new(filters: [])
    colored = described_class.from_violations([violation], color: true).message
    plain = described_class.from_violations([violation], color: false).message

    expect(colored).to include("\e[")
    expect(colored.gsub(/\e\[\d+m/, '')).to eq(plain)
  end

  it 'shapes a negated framework expectation without adapter-owned prose' do
    violation = ArchUnit::EmptyTestViolation.new(filters: [])

    expect(described_class.from_violations(
             [violation], color: false, expected_to_pass: false
           )).to be_passed
    result = described_class.from_violations([], color: false, expected_to_pass: false)
    expect(result).to be_failed
    expect(result.message).to eq('Expected architecture violations, but none were found.')
    explained = described_class.from_violations(
      [], color: false, expected_to_pass: false, rationale: 'legacy code'
    )
    expect(explained.message).to eq(
      "Expected architecture violations, but none were found.\n\n  Because:  legacy code"
    )
  end

  it 'validates violation collections, colour options, and TestResult values' do
    expect { described_class.from_violations([Object.new]) }
      .to raise_error(ArgumentError, /Violation/)
    expect { described_class.from_violations([], color: :always) }
      .to raise_error(ArgumentError, /color/)
    expect { described_class.from_violations([], expected_to_pass: nil) }
      .to raise_error(ArgumentError, /expected_to_pass/)
    expect { ArchUnit::TestResult.new(passed: nil, message: 'message') }
      .to raise_error(ArgumentError, /passed/)
    expect { ArchUnit::TestResult.new(passed: true, message: '') }
      .to raise_error(ArgumentError, /message/)
  end

  it 'exposes plain formatted messages from the public API' do
    violation = ArchUnit::EmptyTestViolation.new(filters: [])

    expect(ArchUnit.format_violations([violation], color: false)).to eq(
      described_class.from_violations([violation], color: false).message
    )
  end

  it 'validates the optional rationale, but ignores a description that is not one' do
    ['', '   ', false, 42].each do |invalid|
      expect { described_class.from_violations([], rationale: invalid) }
        .to raise_error(ArgumentError, /rationale/)
    end
    message = described_class.from_violations(
      [ArchUnit::Common::Assertion::EmptyTestViolation.new(filters: [])],
      color: false, description: 'files should pass'
    ).message
    expect(message).to start_with("Found 1 architecture violation:\n\n  1. Empty test:")
  end
end
