# frozen_string_literal: true

require 'archunit/cli'
require 'json'
require 'stringio'
require 'tmpdir'
require 'fileutils'

RSpec.describe ArchUnit::CLI do
  around do |example|
    Dir.mktmpdir('archunit-cli-project') do |directory|
      @root = directory
      @config = File.join(directory, '.archunit.rb')
      FileUtils.mkdir_p(File.join(directory, 'app/api'))
      FileUtils.mkdir_p(File.join(directory, 'app/db'))
      File.write(File.join(directory, 'Gemfile'), "raise 'Do not evaluate target Gemfile'")
      File.write(File.join(directory, 'project.gemspec'), "raise 'Do not evaluate target gemspec'")
      File.write(File.join(directory, 'app/api/request.rb'), "raise 'Do not execute target source'")
      File.write(File.join(directory, 'app/db/settings.rb'), 'module Db; DEFAULT ||= 42; end')
      write_config
      example.run
    ensure
      ArchUnit.clear_graph_cache
    end
  end

  def write_config
    File.write(@config, <<~RUBY)
      rule 'API stays out of storage' do
        project_files.in_path('app/api/**').should_not.depend_on_files
          .in_path('app/db/**').because('Keep storage private')
      end
    RUBY
  end

  def invoke(*arguments, cwd: @root)
    output = StringIO.new
    errors = StringIO.new
    code = described_class.run(arguments, out: output, err: errors, cwd:)
    [code, output.string, errors.string]
  end

  def json_check(*arguments)
    code, output, errors = invoke('check', '--format', 'json', *arguments)
    expect(errors).to eq('')
    [code, JSON.parse(output)]
  end

  it 'passes in text mode without executing a target Gemfile, gemspec, or source' do
    code, output, errors = invoke('check')

    expect(code).to eq(0)
    expect(output).to include('[passed] API stays out of storage', 'Because:  Keep storage private')
    expect(errors).to eq('')
  end

  it 'reports a failing import after a source edit, including rationale and versioned JSON' do
    expect(json_check.first).to eq(0)
    File.write(File.join(@root, 'app/api/request.rb'), "require_relative '../db/settings'")
    code, payload = json_check

    expect(code).to eq(1)
    expect(payload).to include('schema_version' => 1, 'status' => 'failed')
    expect(payload['summary']).to eq('rule_count' => 1, 'violation_count' => 1)
    rule = payload['rules'].first
    expect(rule).to include('rationale' => 'Keep storage private', 'status' => 'failed')
    expect(rule['violations'].first).to include(
      'type' => 'ArchUnit::Files::Assertion::FileDependencyViolation',
      'message' => 'File dependency violation',
      'details' => start_with(
        "File 'app/api/request.rb' depends on forbidden file 'app/db/settings.rb'.\n" \
        "app/api/request.rb:1:1 -> app/db/settings.rb   require_relative '../db/settings'"
      )
    )
  end

  it 'renders shared violation wording in text output' do
    File.write(File.join(@root, 'app/api/request.rb'), "require_relative '../db/settings'")
    code, output, errors = invoke

    expect(code).to eq(1)
    expect(output).to include(<<~TEXT)
      [failed] API stays out of storage
        Rule:     files in path 'app/api/**' should not depend on files in path 'app/db/**'
        Because:  Keep storage private
        Compiled: 'app/api/**' = /\\Aapp\\/api(?:\\/.*)?\\z/
                  'app/db/**' = /\\Aapp\\/db(?:\\/.*)?\\z/
        1. File dependency violation
           File 'app/api/request.rb' depends on forbidden file 'app/db/settings.rb'.
           app/api/request.rb:1:1 -> app/db/settings.rb   require_relative '../db/settings'

      #{ArchUnit::Testing::FailureFormatter::CLOSING_NOTE}
    TEXT
    expect(output.scan('Architecture rules record').length).to eq(1)
    expect(errors).to eq('')
  end

  it 'numbers violations per rule and closes a failed run with one note after every rule' do
    File.write(@config, <<~RUBY)
      rule 'API stays out of storage' do
        project_files.in_path('app/api/**').should_not.depend_on_files.in_path('app/db/**')
      end
      rule 'Storage stays out of the API' do
        project_files.in_path('app/db/**').should_not.depend_on_files.in_path('app/api/**')
      end
      rule('Services exist') { project_files.in_path('app/services/**').should.have_no_cycles }
    RUBY
    File.write(File.join(@root, 'app/api/request.rb'), "require_relative '../db/settings'")
    File.write(File.join(@root, 'app/db/settings.rb'), "require_relative '../api/request'")
    code, output, = invoke
    note = ArchUnit::Testing::FailureFormatter::CLOSING_NOTE

    expect(code).to eq(1)
    expect(output).to include(<<~TEXT)
        1. File dependency violation
           File 'app/db/settings.rb' depends on forbidden file 'app/api/request.rb'.
           app/db/settings.rb:1:1 -> app/api/request.rb   require_relative '../api/request'
      [failed] Services exist
    TEXT
    expect(output).to include(
      "  1. Empty test: no file matches 'app/services/**' (the files this rule checks), so it " \
      "checks nothing.\n     This check is deliberate:",
      'with ArchUnit::CheckOptions.new(allow_empty_tests: true) ' \
      "(CLI: rule(\"Services exist\", allow_empty_tests: true)).\n\n#{note}\nAnalysis: available"
    )
    expect(output.scan(/^  1\. /).length).to eq(3)
    expect(output.scan(note).length).to eq(1)
    expect(json_check.last.to_s).not_to include('Architecture rules record', 'Rule:')
  end

  it 'prints no closing note when every failure is an empty test' do
    File.write(@config, "rule('Empty') { project_files.in_path('app/x/**').should.have_no_cycles }")
    code, output, = invoke

    expect(code).to eq(1)
    expect(output).to include('1. Empty test')
    expect(output).not_to include('Architecture rules record')
  end

  it 'preserves import-only defaults and explicitly opts into conditional constant references' do
    File.write(File.join(@root, 'app/api/request.rb'), '::Db::DEFAULT')

    expect(json_check.first).to eq(0)
    code, payload = json_check('--dependency-analysis', 'imports_and_constants')
    expect(code).to eq(1)
    expect(payload['dependency_analysis']).to eq('imports_and_constants')
  end

  it 'does not silently pass a selector matching no files' do
    File.write(@config, "rule('typo') { project_files.in_path('absent/**').should.have_no_cycles }")
    code, payload = json_check

    expect(code).to eq(1)
    expect(payload.dig('rules', 0, 'violations', 0, 'type')).to eq('ArchUnit::Common::Assertion::EmptyTestViolation')
    expect(payload.dig('rules', 0, 'violations', 0, 'details')).to end_with(
      'ArchUnit::CheckOptions.new(allow_empty_tests: true) ' \
      '(CLI: rule("typo", allow_empty_tests: true)).'
    )
  end

  it 'allows an empty selection for one configured rule only' do
    File.write(@config, <<~RUBY)
      rule('not yet', allow_empty_tests: true) { project_files.in_path('absent/**').should.have_no_cycles }
      rule('typo') { project_files.in_path('absent/**').should.have_no_cycles }
    RUBY
    code, output, = invoke

    expect(code).to eq(1)
    expect(output).to include("[passed] not yet\n", "[failed] typo\n")
    File.write(@config, <<~RUBY)
      rule('typo', allow_empty_tests: 'yes') { project_files.should.have_no_cycles }
    RUBY
    code, payload = json_check
    expect(code).to eq(2)
    expect(payload.dig('error', 'message'))
      .to eq("Rule 'typo': allow_empty_tests must be true or false")
  end

  it 'follows File.join and literal send imports only with --extended-dependencies' do
    join = "File.join(__dir__, '../db/settings')"
    File.write(File.join(@root, 'app/api/request.rb'), "require #{join}\n")
    File.write(File.join(@root, 'app/api/sent.rb'), "send(:require_relative, '../db/settings')\n")
    code, payload = json_check
    expect(code).to eq(0)
    expect(payload).not_to have_key('extended_dependencies')
    expect(payload.dig('analysis', 'scopes', 0)).not_to have_key('extended_dependencies')

    code, payload = json_check('--extended-dependencies')
    expect(code).to eq(1)
    expect(payload).to include('extended_dependencies' => true)
    expect(payload.dig('analysis', 'scopes', 0)).to include('extended_dependencies' => true)
    details = payload.dig('rules', 0, 'violations').map { |violation| violation['details'] }
    expect(details).to eq(
      ["File 'app/api/request.rb' depends on forbidden file 'app/db/settings.rb'.\n" \
       "app/api/request.rb:1:1 -> app/db/settings.rb   require #{join}",
       "File 'app/api/sent.rb' depends on forbidden file 'app/db/settings.rb'.\n" \
       "app/api/sent.rb:1:1 -> app/db/settings.rb   send(:require_relative, '../db/settings')"]
    )
    expect(invoke('check', '--extended-dependencies')[1])
      .to include('Extended dependencies: enabled')
  end

  it 'fails, not errors, for custom violations whose message needs arguments or raises' do
    File.write(@config, <<~RUBY)
      rule('custom') do
        Class.new do
          include ArchUnit::Checkable
          define_method(:perform_check) do |_options|
            localized = Class.new(ArchUnit::Violation) { def message(locale) = locale }
            raising = Class.new(ArchUnit::Violation) { def message = raise('unavailable') }
            [localized.new, raising.new]
          end
        end.new
      end
    RUBY

    code, output, errors = invoke('check')
    expect([code, errors]).to eq([1, ''])
    expect(output).to include('[failed] custom', 'It has no printable fields.')
    code, payload = json_check
    expect(code).to eq(1)
    expect(payload.dig('summary', 'violation_count')).to eq(2)
  end

  it 'checks a custom Checkable that defines its own rule_description' do
    File.write(@config, <<~RUBY)
      rule('custom') do
        Class.new do
          include ArchUnit::Checkable
          def rule_description = 'services must be small'
          private
          def perform_check(_options) = []
        end.new
      end
    RUBY
    code, output, = invoke

    expect(code).to eq(0)
    expect(output).to include("[passed] custom\n")
    expect(output).not_to include('Rule:')
  end

  it 'reports a module name written in another encoding' do
    File.write(@config, <<~RUBY)
      rule('no gems in api') do
        project_files.in_path('app/api/**').should_not.depend_on_external_modules.matching('*')
      end
    RUBY
    File.binwrite(File.join(@root, 'app/api/request.rb'),
                  "# encoding: iso-8859-1\nrequire \"caf\xE9\"\n".b)
    code, output, = invoke
    json_code, payload = json_check

    expect([code, json_code]).to eq([1, 1])
    sentence = "File 'app/api/request.rb' depends on forbidden external module 'café'."
    location = 'app/api/request.rb:2:1 -> café   require "café"'
    expect(output).to include("#{sentence}\n     #{location}")
    expect(payload.dig('rules', 0, 'violations', 0, 'details')).to eq("#{sentence}\n#{location}")
  end

  it 'requires an explicit Rails helper opt-in and reports it in JSON' do
    File.write(File.join(@root, 'app/api/request.rb'), "require_dependency 'app/db/settings'")
    expect(json_check.first).to eq(0)
    code, payload = json_check('--rails-imports')
    expect(code).to eq(1)
    expect(payload).to include('rails_imports' => true, 'load_paths' => [])
    expect(payload.fetch('rules').first.fetch('violations').first.fetch('details'))
      .to include('app/db/settings.rb')
    expect(json_check('--rails-imports', '--no-rails-imports').first).to eq(0)
  end

  it 'supports explicit project-local CLI load paths and validates their boundaries' do
    File.write(File.join(@root, 'app/api/request.rb'), "require_dependency 'settings'")
    code, payload = json_check('--rails-imports', '--load-path', 'app/db')
    expect(code).to eq(1)
    expect(payload.fetch('load_paths')).to eq(['app/db'])
    code, payload = json_check('--rails-imports', '--load-path', File.dirname(@root))
    expect(code).to eq(2)
    expect(payload.dig('error', 'message')).to include('load path must stay inside')
  end

  it 'describes the explicit Rails mode in text output without booting the application' do
    File.write(File.join(@root, 'app/api/request.rb'), "require_dependency 'settings'")
    code, output, errors = invoke('check', '--rails-imports', '--load-path', 'app/db')
    expect(code).to eq(1)
    expect(output).to include('Rails require_dependency imports: enabled')
    expect(errors).to eq('')
  end

  it 'excludes explicit generator templates read-only and keeps all other syntax failures fatal' do
    template = File.join(@root, 'lib/generators/templates/migration.rb')
    FileUtils.mkdir_p(File.dirname(template))
    File.write(template, '<%= migration_class_name %>')
    code, payload = json_check
    expect(code).to eq(2)
    expect(payload.dig('error', 'guidance').join(' ')).to include('--exclude-source')
    code, payload = json_check('--exclude-source', 'lib/generators/templates/migration.rb')
    expect(code).to eq(0)
    expect(payload.fetch('source_exclusions')).to eq(['lib/generators/templates/migration.rb'])
    expect(File.read(template)).to eq('<%= migration_class_name %>')
    expect(File.exist?(File.join(@root, '.archignore'))).to be(false)
    File.write(File.join(@root, 'app/broken.rb'), 'class Broken <')
    expect(json_check('--exclude-source', 'lib/generators/templates/migration.rb').first).to eq(2)
  end

  it 'accepts repeatable source exclusions and does not turn empty analysis into a pass' do
    %w[first second].each do |name|
      File.write(File.join(@root, "#{name}.rb"), '<%= invalid %>')
    end
    result = json_check('--exclude-source', 'first.rb', '--exclude-source', 'second.rb')
    expect(result.first).to eq(0)
    expect(json_check('--exclude-source', '**/*.rb').first).to eq(1)
    expect(json_check('--exclude-source', '!app/**').first).to eq(2)
  end

  it 'reports structured parse diagnostics with a technical-error status, not a rule violation' do
    File.write(File.join(@root, 'app/db/settings.rb'), 'class Broken <')
    code, payload = json_check

    expect(code).to eq(2)
    expect(payload).to include('status' => 'error')
    expect(payload['error']).to include('type' => 'ArchUnit::SourceParseError',
                                        'rule_name' => 'API stays out of storage')
    expect(payload.dig('error', 'diagnostics').first).to include(
      'path' => include('settings.rb'), 'line' => 1, 'column' => be_positive,
      'message' => be_a(String)
    )
  end

  it 'checks every rule and preserves completed results if a later rule raises' do
    File.open(@config, 'a') do |file|
      file.puts "rule('missing') { project_files.in_path('missing/**').should.have_no_cycles }"
    end
    code, payload = json_check
    expect(code).to eq(1)
    expect(payload['rules'].map { |rule| rule['status'] }).to eq(%w[passed failed])

    File.open(@config, 'a') do |file|
      file.puts "rule('broken') { project_files.should.adhere_to(" \
                "->(_file) { raise 'custom failure' }, 'custom') }"
    end
    code, payload = json_check
    expect(code).to eq(2)
    expect(payload.dig('error', 'rule_name')).to eq('broken')
    expect(payload['rules'].length).to eq(2)
  end

  it 'honors project exclusions' do
    File.write(File.join(@root, 'app/api/request.rb'), '::Db::DEFAULT')
    File.write(File.join(@root, '.archignore'), "app/db/\n")

    expect(json_check('--dependency-analysis', 'imports_and_constants').first).to eq(0)
  end

  it 'explains configured names and rationale without parsing malformed target source' do
    File.write(File.join(@root, 'app/api/request.rb'), 'class Broken <')
    expect(Prism).not_to receive(:parse)
    code, output, errors = invoke('explain', '--format=json')
    payload = JSON.parse(output)

    expect(code).to eq(0)
    expect(payload['status']).to eq('configured')
    expect(payload.dig('rules', 0, 'status')).to eq('not_checked')
    expect(payload.dig('rules', 0, 'rationale')).to eq('Keep storage private')
    expect(errors).to eq('')
  end

  it 'clearly labels text explanations as not evaluated' do
    code, output, = invoke('explain')

    expect(code).to eq(0)
    expect(output).to include('not evaluated', '[not_checked] API stays out of storage')
  end

  it 'uses an explicit config and root even when invoked from elsewhere' do
    custom = File.join(@root, 'custom.rb')
    FileUtils.mv(@config, custom)
    code, output, errors = invoke('check', '--project', @root, '--config', custom,
                                  cwd: File.dirname(@root))

    expect(code).to eq(0)
    expect(output).to include(@root, custom)
    expect(errors).to eq('')
  end

  it 'handles help and version without loading configuration' do
    File.write(@config, "raise 'Do not load configuration for informational commands'")

    expect(invoke('--help')[0..1]).to match(
      [0, include('Usage:', '--dependency-analysis', '--cycle-reporting MODE',
                  'File cycles: exhaustive (default),', '--[no-]extended-dependencies')]
    )
    expect(invoke('--version')[0..1]).to eq([0, "#{ArchUnit::VERSION}\n"])
  end

  it 'reports missing configuration as an error on stderr in text mode' do
    FileUtils.rm_f(@config)
    code, output, errors = invoke('check')

    expect(code).to eq(2)
    expect(output).to eq('')
    expect(errors).to include('ArchUnit error:', '.archunit.rb')
  end

  ['# no rules', 'exit 0', 'rule(', "raise 'bad configuration'",
   "require 'archunit_missing_cli_dependency'",
   "rule('incomplete') { project_files }", "rule('name')", "rule('') { nil }"].each do |source|
    it "does not pass invalid configuration #{source.inspect}" do
      File.write(@config, source)
      code, payload = json_check

      expect(code).to eq(2)
      expect(payload['status']).to eq('error')
      expect(payload['error']['message']).not_to be_empty
    end
  end

  it 'rejects unknown flags as JSON even before the output-format flag' do
    code, output, errors = invoke('check', '--unknown', '--format=json')

    expect(code).to eq(2)
    expect(JSON.parse(output).dig('error', 'type')).to eq('OptionParser::InvalidOption')
    expect(errors).to eq('')
  end

  it 'initializes an explicit destination with a usable cycle-check starter' do
    destination = File.join(@root, 'new-config.rb')
    code, output, errors = invoke('init', '--config', destination)
    expect(code).to eq(0)
    expect(output).to include('initialized', 'trusted Ruby configuration')
    expect(errors).to eq('')
    expect(File.read(destination)).to include('have_no_cycles', 'lib/**/*.rb')

    FileUtils.mkdir_p(File.join(@root, 'lib'))
    File.write(File.join(@root, 'lib/clean.rb'), 'class Clean; end')
    expect(invoke('check', '--config', destination).first).to eq(0)
  end

  it 'never overwrites an existing configuration or directory' do
    original = File.binread(@config)

    expect(invoke('init').first).to eq(2)
    expect(File.binread(@config)).to eq(original)
    expect(invoke('init', '--config', File.join(@root, 'app')).first).to eq(2)
    expect(File.directory?(File.join(@root, 'app'))).to be(true)
  end

  it 'refuses an existing filesystem entry before attempting to open a configuration' do
    link = File.join(@root, 'simulated-linked-config.rb')
    allow(File).to receive(:lstat).with(link).and_return(double('existing filesystem entry'))
    expect(File).not_to receive(:open)

    code, output, errors = invoke('init', '--config', link, '--format=json')
    expect(code).to eq(2)
    expect(JSON.parse(output).dig('error', 'type')).to eq('Errno::EEXIST')
    expect(errors).to eq('')
  end

  it 'never follows or replaces a dangling configuration symlink during init' do
    link = File.join(@root, 'linked-config.rb')
    target = File.join(@root, 'missing-config.rb')
    begin
      File.symlink(target, link)
    rescue NotImplementedError, Errno::EPERM, Errno::EACCES
      skip 'creating symlinks is not available for this user or platform'
    end

    expect(invoke('init', '--config', link).first).to eq(2)
    expect(File.symlink?(link)).to be(true)
    expect(File.exist?(target)).to be(false)
  end
end
