# frozen_string_literal: true

require 'fileutils'
require 'pathname'
require 'tmpdir'

RSpec.describe ArchUnit::Extraction::AnalysisMode do
  around do |example|
    Dir.mktmpdir('archunit-analysis-mode') do |directory|
      @root = Pathname.new(directory).realpath
      source('Gemfile', "raise 'do not evaluate the Gemfile'\n")
      source('app/models/order.rb',
             'class Order < ApplicationRecord; def pay = PaymentService.call; end')
      source('app/services/payment_service.rb', 'class PaymentService; end')
      ArchUnit.clear_graph_cache
      example.run
      ArchUnit.clear_graph_cache
    end
  end

  def source(path, contents)
    file = @root.join(path)
    FileUtils.mkdir_p(file.dirname)
    file.binwrite(contents)
  end

  def lockfile(path: [], gem: [], dependencies: [])
    requirements = path.map { |name| "      #{name} (>= 1)\n" }.join
    remote = gem.map { |name| "    #{name} (1.0)\n      zeitwerk (~> 2.6)\n" }.join
    direct = dependencies.map { |name| "  #{name}\n" }.join
    source('Gemfile.lock', "PATH\n  remote: .\n  specs:\n    shop (1.0)\n#{requirements}\n" \
                           "GEM\n  remote: https://rubygems.org/\n  specs:\n#{remote}\n" \
                           "PLATFORMS\n  ruby\n\nDEPENDENCIES\n#{direct}")
  end

  def targets(options = nil)
    ArchUnit::Extraction.extract_graph(@root, options:)
                        .select { |edge| edge.source == 'app/models/order.rb' && !edge.external }
                        .map(&:target) - ['app/models/order.rb']
  end

  it 'analyses constants by default in a Rails application' do
    source('config/application.rb', "raise 'do not boot Rails'\n")

    expect(described_class.detect(@root)).to eq(:imports_and_constants)
    expect(targets).to eq(['app/services/payment_service.rb'])
    expect(targets(ArchUnit::CheckOptions.new(rails_imports: true)))
      .to eq(['app/services/payment_service.rb'])
  end

  it 'analyses constants by default when the project itself depends on Rails or Zeitwerk' do
    [{ dependencies: %w[rails] }, { dependencies: %w[shop! zeitwerk] },
     { path: %w[railties] }, { path: %w[zeitwerk] }].each do |declared|
      lockfile(**declared)
      ArchUnit.clear_graph_cache

      expect([declared, targets]).to eq([declared, ['app/services/payment_service.rb']])
    end
  end

  it 'keeps import analysis for other projects, including indirect Zeitwerk users' do
    lockfile(gem: %w[dry-core], dependencies: %w[dry-core])

    expect(described_class.detect(@root)).to eq(:imports)
    expect(targets).to be_empty
    expect(targets(ArchUnit::CheckOptions.new(dependency_analysis: :imports_and_constants)))
      .to eq(['app/services/payment_service.rb'])
  end

  it 'honours an explicit mode and resolves only :auto' do
    source('config/application.rb', "raise 'do not boot Rails'\n")
    imports = ArchUnit::CheckOptions.new(dependency_analysis: :imports)

    expect(targets(imports)).to be_empty
    expect(described_class.resolve(imports, @root)).to equal(imports)
    expect(described_class.resolve(ArchUnit::CheckOptions.new, @root))
      .to eq(ArchUnit::CheckOptions.new(dependency_analysis: :imports_and_constants))
    expect(ArchUnit::Extraction.extract_dependencies(@root).map(&:target))
      .to include('app/services/payment_service.rb')
  end

  it 'reads lockfile sections from gems.locked with Windows line endings' do
    source('gems.locked', "GEM\r\n  remote: https://rubygems.org/\r\n  specs:\r\n    " \
                          "zeitwerk (2.6.0)\r\n\r\nDEPENDENCIES\r\n  zeitwerk\r\n")

    expect(described_class.detect(@root)).to eq(:imports_and_constants)
  end
end
