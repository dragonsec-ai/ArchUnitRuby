# frozen_string_literal: true

RSpec.describe ArchUnit::Testing::ViolationFactory do
  def projected_edge(source, target, external: false, references: [])
    evidence = references.map do |line, column, text|
      ArchUnit::DependencyEvidence.new(source:, kind: :require, name: target, line_number: line,
                                       column:, text:)
    end
    raw = ArchUnit::Edge.new(source:, target:, external:, evidence:)
    ArchUnit::ProjectedEdge.new(
      source_label: source, target_label: target, cumulated_edges: [raw]
    )
  end

  let(:empty_test_explanation) do
    <<~TEXT.chomp
      This check is deliberate: a rule that selects no files always passes and protects nothing.
      Usually the pattern has a typo, or the files were moved or renamed.
      If the selection is meant to be empty, or you have another clear reason, you can turn this check off with ArchUnit::CheckOptions.new(allow_empty_tests: true).
    TEXT
  end

  def file_info(path)
    ArchUnit::FileInfo.new(
      path:, name: File.basename(path, '.rb'), extension: '.rb',
      directory: File.dirname(path), content: '# fixture', lines_of_code: 1
    )
  end

  it 'explains an empty selection with every pattern as written' do
    filters = [
      ArchUnit::RegexFactory.folder_matcher('lib/servics/**', except: 'lib/servics/legacy/**'),
      ArchUnit::RegexFactory.filename_matcher(/_service\.rb\z/)
    ]
    formatted = described_class.from_violation(
      ArchUnit::EmptyTestViolation.new(filters:, is_negated: true)
    )

    expect(formatted.message).to eq(
      "Empty test: no file matches 'lib/servics/**' except 'lib/servics/legacy/**' and " \
      '/_service\.rb\z/ (the files this rule checks), so it checks nothing.'
    )
    expect(formatted.details).to eq(empty_test_explanation)
  end

  it 'names classes and an unfiltered scope in empty-test explanations' do
    classes = described_class.from_violation(
      ArchUnit::EmptyTestViolation.new(
        filters: [ArchUnit::RegexFactory.classname_matcher('*Srvice')], subject_kind: :class
      )
    )
    unfiltered = described_class.from_violation(ArchUnit::EmptyTestViolation.new(filters: []))

    expect(classes.message).to eq(
      "Empty test: no class matches '*Srvice' (the classes this rule checks), so it checks nothing."
    )
    expect(classes.details).to include('selects no classes', 'the classes were moved')
    expect(unfiltered.message)
      .to eq('Empty test: this rule found no files to check, so it checks nothing.')
    expect(unfiltered.details).to eq(empty_test_explanation)
  end

  it 'formats positive and negated file pattern violations' do
    filter = ArchUnit::RegexFactory.filename_matcher('*_service.rb')
    node = ArchUnit::ProjectedNode.new(label: 'lib/order.rb')
    positive = ArchUnit::FilePatternViolation.new(
      check_filter: filter, projected_node: node
    )
    negative = ArchUnit::FilePatternViolation.new(
      check_filter: filter, projected_node: node, is_negated: true
    )

    expect(described_class.from_violation(positive).details).to eq(
      "File 'lib/order.rb' does not match required filename pattern '*_service.rb'."
    )
    expect(described_class.from_violation(negative).details).to include('matches forbidden')
  end

  it 'prints one location line per reference, sorted, and never invents a position' do
    internal = projected_edge(
      'lib/api.rb', 'lib/database.rb',
      references: [[7, 5, "require_relative(\n  'database'\n)"], [3, 1, "require 'database'"]]
    )
    external = projected_edge('lib/api.rb', 'faraday', external: true)
    internal_violation = ArchUnit::FileDependencyViolation.new(
      dependency: internal, is_negated: true
    )
    external_violation = ArchUnit::ExternalModuleDependencyViolation.new(
      dependency: external
    )

    expect(described_class.from_violation(internal_violation)).to have_attributes(
      message: 'File dependency violation',
      details: "File 'lib/api.rb' depends on forbidden file 'lib/database.rb'.\n" \
               "lib/api.rb:3:1 -> lib/database.rb   require 'database'\n" \
               "lib/api.rb:7:5 -> lib/database.rb   require_relative( 'database' )"
    )
    expect(described_class.from_violation(external_violation)).to have_attributes(
      message: 'External module dependency violation',
      details: "File 'lib/api.rb' depends on external module outside the allowlist 'faraday'.\n" \
               'lib/api.rb -> faraday'
    )
    allowlist_violation = ArchUnit::FileDependencyViolation.new(dependency: internal)
    expect(described_class.from_violation(allowlist_violation).details).to start_with(
      "File 'lib/api.rb' depends on file outside the allowed target set 'lib/database.rb'.\n"
    )
  end

  it 'keeps source text printable whatever its encoding and omits what is unknown' do
    binary = "require '\xFF'".dup.force_encoding(Encoding::BINARY)
    invalid = "require '\xFF'".dup.force_encoding(Encoding::UTF_8)
    dependency = projected_edge('lib/api.rb', 'lib/x.rb',
                                references: [[1, 1, binary], [2, 1, invalid], [3, nil, nil]])
    violation = ArchUnit::FileDependencyViolation.new(dependency:)

    expect(described_class.from_violation(violation).details).to eq(
      "File 'lib/api.rb' depends on file outside the allowed target set 'lib/x.rb'.\n" \
      "lib/api.rb:1:1 -> lib/x.rb   #{binary.dump}\n" \
      "lib/api.rb:2:1 -> lib/x.rb   #{invalid.dump}\n" \
      'lib/api.rb:3 -> lib/x.rb'
    )
  end

  it 'prints names written in other encodings next to UTF-8 paths' do
    latin1 = ->(text) { text.encode(Encoding::ISO_8859_1) }
    reference = [2, 1, latin1.call('require "café"')]
    dependency = projected_edge(
      'lib/café.rb', latin1.call('café'), external: true, references: [reference]
    )
    violation = ArchUnit::ExternalModuleDependencyViolation.new(dependency:, is_negated: true)
    no_evidence = ArchUnit::ExternalModuleDependencyViolation.new(
      dependency: projected_edge('lib/café.rb', latin1.call('café'), external: true)
    )

    expect(described_class.from_violation(violation)).to have_attributes(
      message: 'External module dependency violation',
      details: "File 'lib/café.rb' depends on forbidden external module 'café'.\n" \
               'lib/café.rb:2:1 -> café   require "café"'
    )
    expect(described_class.from_violation(no_evidence).details).to eq(
      "File 'lib/café.rb' depends on external module outside the allowlist 'café'.\n" \
      'lib/café.rb -> café'
    )
  end

  it 'formats each edge of a cycle with its references' do
    first = projected_edge('lib/a.rb', 'lib/b.rb', references: [[1, 1, "require_relative 'b'"]])
    second = projected_edge('lib/b.rb', 'lib/a.rb', references: [[2, 3, "require_relative 'a'"]])
    violation = ArchUnit::CycleViolation.new(cycle: [first, second])
    witness = ArchUnit::CycleViolation.new(cycle: [first, second], witness: true)

    expect(described_class.from_violation(violation)).to have_attributes(
      message: 'Circular dependency detected',
      details: "Cycle: lib/a.rb -> lib/b.rb -> lib/a.rb.\n" \
               "lib/a.rb:1:1 -> lib/b.rb   require_relative 'b'\n" \
               "lib/b.rb:2:3 -> lib/a.rb   require_relative 'a'"
    )
    expect(described_class.from_violation(witness)).to have_attributes(
      message: 'Circular dependency detected',
      details: start_with("Cycle witness (not exhaustive): lib/a.rb -> lib/b.rb -> lib/a.rb.\n")
    )
  end

  it 'keeps the user message and FileInfo evidence for custom violations' do
    violation = ArchUnit::CustomFileViolation.new(
      file_info: file_info('lib/legacy.rb'), message: 'legacy source forbidden',
      is_negated: true
    )

    expect(described_class.from_violation(violation)).to have_attributes(
      message: 'legacy source forbidden',
      details: "File 'lib/legacy.rb' matched the forbidden predicate."
    )
  end

  it 'formats architectural metric zone evidence' do
    metric_file = ArchUnit::MetricFileInfo.new(
      path: 'lib/concrete.rb', lines_of_code: 10, statement_count: 2,
      import_count: 0, class_count: 1, function_count: 0
    )
    distance_info = ArchUnit::DistanceInfo.new(
      file_info: metric_file, afferent_coupling: 1,
      efferent_coupling: 0, project_file_count: 2
    )
    violation = ArchUnit::MetricZoneViolation.new(distance_info:, zone: :pain)

    expect(described_class.from_violation(violation)).to have_attributes(
      message: 'Metric zone violation',
      details: "File 'lib/concrete.rb' is in the zone of pain " \
               '(abstractness=0.00, instability=0.00).'
    )
  end

  it 'formats custom metric values with their full class evidence' do
    class_info = ArchUnit::ClassInfo.new(name: 'Order', file_path: 'lib/order.rb')
    violation = ArchUnit::CustomMetricViolation.new(
      class_info:, metric_name: 'member score',
      description: 'Keep the class focused', value: 12.5
    )

    expect(described_class.from_violation(violation)).to have_attributes(
      message: 'Custom metric violation',
      details: "Class 'Order' in 'lib/order.rb' has member score=12.5; " \
               'Keep the class focused.'
    )
  end

  it 'formats layer allowlist and blocklist violations with edge evidence' do
    edge = projected_edge('app/api/orders.rb', 'app/database/orders.rb',
                          references: [[2, 1, "require 'database/orders'"]])
    allowlist = ArchUnit::LayerDependencyViolation.new(
      dependency: edge, source_layer: 'api', target_layer: 'database',
      rule: :may_only_depend_on_layers
    )
    blocklist = ArchUnit::LayerDependencyViolation.new(
      dependency: edge, source_layer: 'api', target_layer: 'database',
      rule: :may_not_depend_on_layers
    )

    expect(described_class.from_violation(allowlist)).to have_attributes(
      message: 'Layer dependency violation',
      details: "Layer 'api' depends on layer outside its allowlist 'database' via " \
               "'app/api/orders.rb' -> 'app/database/orders.rb'.\n" \
               "app/api/orders.rb:2:1 -> app/database/orders.rb   require 'database/orders'"
    )
    expect(described_class.from_violation(blocklist).details)
      .to start_with("Layer 'api' depends on forbidden layer 'database' via ")
  end

  it 'formats forbidden slice dependency evidence' do
    dependency = projected_edge('lib/api.rb', 'lib/retrieval.rb',
                                references: [[4, 2, 'Retrieval::Store']])
    violation = ArchUnit::SliceDependencyViolation.new(
      dependency:, source_slice: 'api', target_slice: 'retrieval',
      rule: :contain_dependency, is_negated: true
    )

    expect(described_class.from_violation(violation)).to have_attributes(
      message: 'Slice dependency violation',
      details: "Slice 'api' depends on forbidden slice 'retrieval'.\n" \
               'lib/api.rb:4:2 -> lib/retrieval.rb   Retrieval::Store'
    )
  end

  it 'formats slice dependencies rejected by a diagram' do
    dependency = projected_edge('lib/services.rb', 'lib/database.rb')
    violation = ArchUnit::SliceDependencyViolation.new(
      dependency:, source_slice: 'services', target_slice: 'database',
      rule: :adhere_to_diagram, is_negated: false
    )

    expect(described_class.from_violation(violation).details).to eq(
      "Slice 'services' has a dependency not allowed by the diagram on 'database'.\n" \
      'lib/services.rb -> lib/database.rb'
    )
  end

  it 'formats unknown future violations by kind and simple fields without object identities' do
    future = Class.new(ArchUnit::Violation) do
      def initialize
        @file = 'lib/api.rb'
        @limits = [1, :soft, nil]
        @node = Object.new
        super
      end
    end
    stub_const('FutureViolation', future)
    explained = Class.new(ArchUnit::Violation) { def message = 'Keep it small' }

    expect(described_class.from_violation(FutureViolation.new)).to have_attributes(
      message: 'Architecture violation (FutureViolation)',
      details: 'file: "lib/api.rb", limits: [1, :soft, nil]'
    )
    expect(described_class.from_violation(explained.new)).to have_attributes(
      message: 'Architecture violation (anonymous Violation subclass)', details: 'Keep it small'
    )
    expect(described_class.from_violation(ArchUnit::Violation.new).details)
      .to eq('It has no printable fields.')
  end

  it 'falls back to the simple fields when a custom message needs arguments or raises' do
    localized = Class.new(ArchUnit::Violation) do
      def initialize
        @file = 'lib/api.rb'
        super
      end

      def message(locale) = "lib/api.rb (#{locale})"
    end
    raising = Class.new(ArchUnit::Violation) { def message = raise('only inside a request') }
    abstract = Class.new(ArchUnit::Violation) { def message = raise(NotImplementedError) }

    expect(described_class.from_violation(localized.new).details).to eq('file: "lib/api.rb"')
    [raising, abstract].each do |violation|
      expect(described_class.from_violation(violation.new).details)
        .to eq('It has no printable fields.')
    end
    expect(ArchUnit.format_violations([raising.new], color: false))
      .to include('Architecture violation (anonymous Violation subclass)')
  end

  it 'returns immutable validated presentation values' do
    formatted = described_class.from_violation(ArchUnit::EmptyTestViolation.new(filters: []))

    expect(formatted).to be_frozen
    expect(formatted.message).to be_frozen
    expect { ArchUnit::TestViolation.new(message: '', details: 'details') }
      .to raise_error(ArgumentError, /message/)
    expect { described_class.from_violation(Object.new) }
      .to raise_error(ArgumentError, /Violation/)
  end
end
