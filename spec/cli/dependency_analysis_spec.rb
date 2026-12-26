# frozen_string_literal: true

require 'archunit/cli'
require 'json'
require 'pathname'
require 'stringio'
require 'tmpdir'

RSpec.describe ArchUnit::CLI, 'automatic dependency analysis' do
  around do |example|
    Dir.mktmpdir('archunit-cli-analysis') do |dir|
      @root = Pathname.new(dir)
      write('Gemfile', "raise 'do not execute target'")
      write('config/application.rb', "raise 'do not boot Rails'")
      write('app/models/order.rb',
            'class Order < ApplicationRecord; def pay = PaymentService.call; end')
      write('app/services/payment_service.rb', 'class PaymentService; end')
      write('.archunit.rb', <<~RUBY)
        rule('models stay below services') do
          project_files.in_folder('app/models/**')
                       .should_not.depend_on_files.in_folder('app/services/**')
        end
      RUBY
      @debt = @root.join('debt.json')
      example.run
    ensure
      ArchUnit.clear_graph_cache
    end
  end

  def write(path, contents)
    @root.join(path).dirname.mkpath
    @root.join(path).write(contents)
  end

  def invoke(*arguments, command: 'check')
    out = StringIO.new
    code = described_class.run([command, '--format', 'json', *arguments],
                               cwd: @root.to_s, out:, err: StringIO.new)
    [code, command == 'baseline' ? nil : JSON.parse(out.string)]
  end

  def summary(result)
    code, json = result
    [code, json['dependency_analysis'], json.dig('summary', 'violation_count')]
  end

  it 'checks a Rails project with constant analysis unless a mode is given' do
    expect(summary(invoke)).to eq([1, 'imports_and_constants', 1])
    expect(summary(invoke('--dependency-analysis', 'auto'))).to eq([1, 'imports_and_constants', 1])
    expect(summary(invoke('--dependency-analysis', 'imports'))).to eq([0, 'imports', 0])
  end

  it 'keeps the mode a baseline was recorded with unless a mode is given' do
    write('app/models/order.rb', "require_relative '../services/payment_service'\nclass Order; end")
    expect(invoke('--output', @debt.to_s, '--dependency-analysis', 'imports',
                  command: 'baseline').first).to eq(0)
    contexts = JSON.parse(@debt.read)['entries'].flat_map { |entry| entry['context'] }
    expect(contexts.map { |context| context['dependency_analysis'] }.uniq).to eq(['imports'])

    code, json = invoke('--baseline', @debt.to_s)
    expect([code, json['dependency_analysis']]).to eq([0, 'imports'])
    expect(json['baseline']).to include('accepted_count' => 1, 'stale_count' => 0)
    code, json = invoke('--baseline', @debt.to_s, '--dependency-analysis', 'auto')
    expect([code, json['dependency_analysis']]).to eq([1, 'imports_and_constants'])
    expect(json['baseline']).to include('new_count' => 1, 'stale_count' => 1)
  end

  it 'records the detected mode in new baselines and checks them with it' do
    expect(invoke('--output', @debt.to_s, command: 'baseline').first).to eq(0)
    contexts = JSON.parse(@debt.read)['entries'].flat_map { |entry| entry['context'] }
    expect(contexts.map { |context| context['dependency_analysis'] }.uniq)
      .to eq(['imports_and_constants'])

    code, json = invoke('--baseline', @debt.to_s)
    expect([code, json['dependency_analysis']]).to eq([0, 'imports_and_constants'])
    expect(json['baseline']).to include('accepted_count' => 1, 'stale_count' => 0)
  end
end
