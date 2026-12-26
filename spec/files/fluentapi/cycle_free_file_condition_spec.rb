# frozen_string_literal: true

require 'fileutils'
require 'pathname'
require 'tmpdir'

RSpec.describe ArchUnit::Files::FluentApi::CycleFreeFileCondition do
  around do |example|
    Dir.mktmpdir('archunit-files-cycle') do |directory|
      @project_root = Pathname.new(directory).realpath
      @project_root.join('Gemfile').write('')
      ArchUnit.clear_graph_cache
      example.run
      ArchUnit.clear_graph_cache
    end
  end

  def create_file(relative_path, contents = '# fixture')
    path = @project_root.join(relative_path)
    FileUtils.mkdir_p(path.dirname)
    path.write(contents)
    path
  end

  it 'completes the first sentence-like file rule with no violations' do
    create_file('lib/a.rb', "require_relative 'b'\n")
    create_file('lib/b.rb')

    rule = ArchUnit.project_files(@project_root).should.have_no_cycles

    expect(rule).to be_a(ArchUnit::Checkable)
    expect(rule).to be_frozen
    expect(rule.check).to eq([])
  end

  it 'reports a witness only for cycles wholly within the selected files' do
    create_file('a.rb', "require_relative 'b'\nrequire_relative 'c'")
    create_file('b.rb', "require_relative 'a'")
    create_file('c.rb', "require_relative 'd'")
    create_file('d.rb', "require_relative 'c'")
    files = ArchUnit.files(@project_root)
    options = ArchUnit::CheckOptions.new(cycle_reporting: :witness)
    expect(files.should.have_no_cycles.check(options).map(&:path))
      .to eq([%w[a.rb b.rb a.rb], %w[c.rb d.rb c.rb]])
    selected = files.in_path('a.rb').should.have_no_cycles
    expect(selected.check(options)).to be_empty
    missing = files.in_path('missing.rb').should.have_no_cycles
    expect(missing.check(options).first).to be_a(ArchUnit::EmptyTestViolation)
  end

  it 'reports the shortest cycle through each file by default and every cycle on request' do
    create_file('a.rb', "require_relative 'b'\nrequire_relative 'c'")
    create_file('b.rb', "require_relative 'c'\nrequire_relative 'a'")
    create_file('c.rb', "require_relative 'a'")
    rule = ArchUnit.files(@project_root).should.have_no_cycles

    expect(ArchUnit::CheckOptions.new.cycle_reporting).to eq(:shortest)
    expect(rule.check.map(&:path)).to eq([%w[a.rb b.rb a.rb], %w[a.rb c.rb a.rb]])
    exhaustive = rule.check(ArchUnit::CheckOptions.new(cycle_reporting: :exhaustive))
    expect(exhaustive.map(&:path)).to contain_exactly(
      %w[a.rb b.rb a.rb], %w[a.rb c.rb a.rb], %w[a.rb b.rb c.rb a.rb]
    )
  end

  it 'keeps the default report small where elementary cycles explode' do
    files = (1..8).map { |index| "f#{index}.rb" }
    files.each do |file|
      create_file(file, (files - [file]).map { |other| "require_relative '#{other}'" }.join("\n"))
    end

    # Eight files that all load each other have 16,064 elementary cycles.
    violations = ArchUnit.files(@project_root).should.have_no_cycles.check
    expect(violations.map(&:path)).to eq(files.drop(1).map { |file| ['f1.rb', file, 'f1.rb'] })
  end

  it 'reports every cycle as a readable closed path' do
    create_file('lib/a.rb', "require_relative 'b'\n")
    create_file('lib/b.rb', "require_relative 'a'\n")

    violation = ArchUnit.files(@project_root).should.have_no_cycles.check.fetch(0)

    expect(violation).to be_a(ArchUnit::Files::Assertion::CycleViolation)
    expect(violation.path).to eq(['lib/a.rb', 'lib/b.rb', 'lib/a.rb'])
  end

  it 'checks only cycles wholly contained in the selected file scope' do
    create_file('lib/cyclic/a.rb', "require_relative 'b'\n")
    create_file('lib/cyclic/b.rb', "require_relative 'a'\n")
    isolated = create_file('lib/isolated.rb')

    rule = ArchUnit.project_files(@project_root).in_file('lib/isolated.rb')
                   .should.have_no_cycles

    expect(isolated).to be_file
    expect(rule.check).to eq([])
  end

  it 'returns an empty-test violation unless empty scopes are explicitly allowed' do
    create_file('lib/present.rb')
    rule = ArchUnit.project_files(@project_root).in_folder('missing/**')
                   .should.have_no_cycles

    expect(rule.check).to contain_exactly(
      ArchUnit::EmptyTestViolation.new(filters: rule.filters)
    )
    options = ArchUnit::CheckOptions.new(allow_empty_tests: true)
    expect(rule.check(options)).to eq([])
  end

  it 'is available in the positive mood only' do
    positive = ArchUnit.project_files(@project_root).should
    negative = ArchUnit.project_files(@project_root).should_not

    expect(positive).to respond_to(:have_no_cycles)
    expect(negative).not_to respond_to(:have_no_cycles)
  end
end
