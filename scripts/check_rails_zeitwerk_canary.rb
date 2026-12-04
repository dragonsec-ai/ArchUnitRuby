# frozen_string_literal: true

require 'archunit'
require 'archunit/cli'
require 'fileutils'
require 'json'
require 'pathname'
require 'stringio'
require 'tmpdir'

# The only executed configuration is written by this harness. Discourse files
# are input data; no Gemfile, Rails environment, or application code is loaded.
module RailsZeitwerkCanary
  REVISION = '2de9c9be4f89e392fe500dd27f928d6b1184bf09'
  CONTROLLER = 'app/controllers/about_controller.rb'
  SERVICE = 'app/services/badge_granter.rb'
  MODEL = 'app/models/badge.rb'
  FILES = [CONTROLLER, SERVICE, MODEL, 'config/application.rb'].freeze
  MODES = %i[imports imports_and_constants].freeze
  ADVISORY = 'rails_no_scoped_imports'

  module_function

  def run(corpus)
    Dir.mktmpdir('archunit-discourse-canary') do |dir|
      root = Pathname.new(dir)
      copy_project(corpus, root)
      results, forbidden_edge = exercise(root)
      { repository: 'discourse/discourse', revision: REVISION, files: FILES, results:,
        forbidden_edge: }
    end
  end

  def exercise(root)
    results = { clean: verify_case(root, codes: [0, 0], advisories: [true, false]) }
    root.join(MODEL).open('ab') { |file| file.write("\n::AboutController\n") }
    results[:forbidden] = verify_case(root, codes: [0, 1], advisories: [true, false])
    forbidden_edge = verify_edge(root)
    allowed_import = "\nrequire_relative '../services/badge_granter'\n"
    root.join(CONTROLLER).open('ab') { |file| file.write(allowed_import) }
    results[:forbidden_with_allowed_import] =
      verify_case(root, codes: [0, 1], advisories: [false, false])
    [results, forbidden_edge]
  end

  def copy_project(corpus, root)
    FILES.each do |path|
      source = corpus.join(path)
      abort "Canary requires pinned Discourse source: #{source}" unless source.file?

      destination = root.join(path)
      destination.dirname.mkpath
      FileUtils.cp(source, destination)
    end
    root.join('Gemfile').write("raise 'do not execute the target Gemfile'\n")
    config = "rule('Discourse Rails layers') { architecture_preset(:rails) }\n"
    root.join('.archunit.rb').write(config)
  end

  def check(root, mode)
    status, report = cli_report(root, mode)
    advisory = Array(report.dig('analysis', 'advisories')).any? { |item| item['code'] == ADVISORY }
    { status:, advisory:, violations: report.fetch('summary').fetch('violation_count') }
  end

  def cli_report(root, mode)
    output = StringIO.new
    errors = StringIO.new
    arguments = ['check', '--format=json', '--dependency-analysis', mode.to_s]
    status = ArchUnit::CLI.run(arguments, cwd: root.to_s, out: output, err: errors)
    report = JSON.parse(output.string)
    abort "Unexpected #{mode} analysis error: #{report.inspect}" if status == 2

    [status, report]
  end

  def verify_case(root, codes:, advisories:)
    MODES.each_with_index.to_h do |mode, index|
      row = check(root, mode)
      expected = { status: codes.fetch(index), advisory: advisories.fetch(index),
                   violations: codes.fetch(index) }
      unless row == expected
        abort "Unexpected #{mode} result: #{row.inspect}, expected #{expected.inspect}"
      end

      [mode, row]
    end
  end

  def verify_edge(root)
    options = ArchUnit::CheckOptions.new(dependency_analysis: :imports_and_constants)
    graph = ArchUnit::Extraction.extract_graph(root, options:)
    edge = graph.find { |item| forbidden?(item) }
    evidence = edge&.evidence&.find { |item| item.kind == :constant_reference }
    abort 'Missing source evidence for the inserted forbidden dependency' unless evidence

    { source: edge.source, target: edge.target, line: evidence.line_number, kind: evidence.kind }
  end

  def forbidden?(edge)
    edge.source == MODEL && edge.target == CONTROLLER && !edge.external
  end
end

abort 'Pass one pinned Discourse source root to check_rails_zeitwerk_canary.rb' unless ARGV.one?

puts JSON.pretty_generate(RailsZeitwerkCanary.run(Pathname.new(ARGV.fetch(0)).expand_path))
