# frozen_string_literal: true

require 'archunit/cli'
require 'json'
require 'pathname'
require 'stringio'
require 'tmpdir'

RSpec.describe ArchUnit::CLI, 'bounded cycle reporting' do
  around do |example|
    Dir.mktmpdir('archunit-cycle-reporting') do |dir|
      @root = Pathname.new(dir)
      @root.join('Gemfile').write("raise 'do not execute target'")
      @root.join('a.rb').write("require_relative 'b'\nrequire_relative 'c'")
      @root.join('b.rb').write("require_relative 'c'\nrequire_relative 'a'")
      @root.join('c.rb').write("require_relative 'a'")
      @config = @root.join('.archunit.rb')
      @config.write("rule('cycles') { project_files.should.have_no_cycles }")
      @debt = @root.join('debt.json')
      example.run
    ensure
      ArchUnit.clear_graph_cache
    end
  end

  def invoke(*arguments, command: 'check', format: 'json')
    out = StringIO.new
    err = StringIO.new
    args = [command, '--format', format, *arguments]
    code = described_class.run(args, cwd: @root.to_s, out:, err:)
    [code, format == 'json' ? JSON.parse(out.string) : out.string]
  end

  let(:flag) { %w[--cycle-reporting witness] }

  it 'keeps the default payload and order identical to explicit exhaustive mode' do
    legacy = invoke
    expect(legacy).to eq(invoke('--cycle-reporting', 'exhaustive'))
    expect(legacy.first).to eq(1)
    expect(legacy.last.dig('summary', 'violation_count')).to eq(3)
    expect(legacy.last).not_to have_key('cycle_reporting')
    expect(invoke('--output', @debt.to_s, command: 'baseline').first).to eq(0)
    bytes = @debt.binread
    accepted = invoke('--baseline', @debt.to_s, '--cycle-reporting', 'exhaustive')
    expect(accepted.last.dig('baseline', 'accepted_count')).to eq(3)
    expect(@debt.binread).to eq(bytes)
  end

  it 'reports the shortest cycle through each file on request' do
    code, json = invoke('--cycle-reporting', 'shortest')
    expect(code).to eq(1)
    # a -> b -> a and a -> c -> a; a -> b -> c -> a is the shortest cycle through no file.
    details = json.dig('rules', 0, 'violations').map { |violation| violation['details'].lines }
    expect(details.map(&:first)).to eq(
      ["Cycle: a.rb -> b.rb -> a.rb.\n", "Cycle: a.rb -> c.rb -> a.rb.\n"]
    )
    expect(details.map { |lines| lines.drop(1).map { |line| line[/\A\S+/] } }).to eq(
      [%w[a.rb:1:1 b.rb:2:1], %w[a.rb:2:1 c.rb:1:1]]
    )
    expect(json).not_to have_key('cycle_reporting')
  end

  it 'accepts every shortest cycle from an exhaustive baseline and reports the rest as stale' do
    baseline = invoke('--output', @debt.to_s, command: 'baseline')
    expect(baseline.first).to eq(0)
    bytes = @debt.binread
    code, json = invoke('--baseline', @debt.to_s, '--cycle-reporting', 'shortest')
    expect(code).to eq(1)
    expect(json['baseline']).to include('accepted_count' => 2, 'new_count' => 0,
                                        'stale_count' => 1)
    accepted = invoke('--baseline', @debt.to_s)
    expect(accepted.first).to eq(0)
    expect(accepted.last.dig('baseline', 'accepted_count')).to eq(3)
    expect(@debt.binread).to eq(bytes)
  end

  it 'accepts its own shortest cycles with a baseline made in shortest mode' do
    shortest = %w[--cycle-reporting shortest]
    expect(invoke('--output', @debt.to_s, *shortest, command: 'baseline').first).to eq(0)
    code, json = invoke('--baseline', @debt.to_s, *shortest)
    expect(code).to eq(0)
    expect(json['baseline']).to include('accepted_count' => 2, 'new_count' => 0,
                                        'stale_count' => 0)
  end

  it 'labels samples as witnesses in text and additive JSON without changing the failed exit' do
    code, json = invoke(*flag)
    expect(code).to eq(1)
    expect(json).to include('cycle_reporting' => 'witness', 'schema_version' => 1)
    expect(json.dig('summary', 'violation_count')).to eq(1)
    expect(json.dig('rules', 0, 'violations', 0)).to include(
      'cycle_reporting' => 'witness', 'type' => ArchUnit::CycleViolation.name
    )
    expect(invoke(*flag, format: 'text').last).to include(
      "1. Circular dependency detected\n" \
      "     Cycle witness (not exhaustive): a.rb -> b.rb -> a.rb.\n"
    )
    @root.join('a.rb').write('# fixed')
    code, json = invoke(*flag)
    expect(code).to eq(0)
    expect(json.dig('summary', 'violation_count')).to eq(0)
  end

  it 'fails before reading config, accepting debt, or touching baseline output' do
    @config.write("raise 'config must not be loaded'")
    @debt.write('unchanged')
    [
      invoke(*flag, '--baseline', @debt.to_s),
      invoke(*flag, '--output', @debt.to_s, '--force', command: 'baseline')
    ].each do |code, json|
      expect(code).to eq(2)
      expect(json.dig('error', 'message')).to include('incompatible with baselines')
    end
    expect(@debt.read).to eq('unchanged')
  end

  it 'also refuses a witness returned by a custom Checkable with local options' do
    expect(invoke('--output', @debt.to_s, command: 'baseline').first).to eq(0)
    bytes = @debt.binread
    @config.write(<<~RUBY)
      rule('cycles') do
        delegate = project_files.should.have_no_cycles
        Class.new do
          include ArchUnit::Checkable
          define_method(:perform_check) do |_options|
            delegate.check(ArchUnit::CheckOptions.new(cycle_reporting: :witness))
          end
        end.new
      end
    RUBY
    calls = [invoke('--baseline', @debt.to_s),
             invoke('--output', @debt.to_s, '--force', command: 'baseline')]
    calls.each do |code, json|
      expect(code).to eq(2)
      expect(json.dig('error', 'message')).to include('incompatible with baselines')
    end
    expect(@debt.binread).to eq(bytes)
  end

  it 'rejects unsupported modes and witness options on non-check commands' do
    expect(invoke('--cycle-reporting', '0').first).to eq(2)
    expect(invoke(*flag, command: 'explain').first).to eq(2)
    expect { ArchUnit::CheckOptions.new(cycle_reporting: 'witness') }
      .to raise_error(ArgumentError, /cycle_reporting/)
  end
end
