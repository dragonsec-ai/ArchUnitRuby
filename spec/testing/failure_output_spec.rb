# frozen_string_literal: true

require 'pathname'
require 'tmpdir'

# Plain-text goldens of complete failure messages, at least one per rule family.
RSpec.describe 'Failure output' do
  around do |example|
    Dir.mktmpdir('archunit-failure-output') do |directory|
      @root = Pathname.new(directory).realpath
      {
        'Gemfile' => '',
        'app/api/request.rb' => "require_relative '../database/store'\nrequire 'json'\n" \
                                "class Request\n  def call(id); end\nend\n",
        'app/database/store.rb' => "require_relative '../api/request'\nclass Store; end\n",
        'app/models/user.rb' => "class User\n  def a; end\n  def b; end\nend\n"
      }.each do |path, code|
        @root.join(path).dirname.mkpath
        @root.join(path).write(code)
      end
      ArchUnit.clear_graph_cache
      example.run
    ensure
      ArchUnit.clear_graph_cache
    end
  end

  before { allow(ArchUnit::Testing::ColorUtils).to receive(:supported?).and_return(false) }

  let(:closing_note) { ArchUnit::Testing::FailureFormatter::CLOSING_NOTE }
  let(:files) { ArchUnit.project_files(@root) }

  def failure(rule, options = nil)
    ArchUnit.assert_passes(rule, options)
    raise 'expected the rule to fail'
  rescue ArchUnit::AssertionFailure => e
    e.message
  end

  it 'states a file dependency rule and its reason, then where each forbidden import is' do
    rule = files.in_folder('app/api/**').should_not.depend_on_files.in_folder('app/database/**')
                .because('the API reaches storage through services')

    expect(failure(rule)).to eq(<<~TEXT.chomp)
      Found 1 architecture violation:

        Rule:     files in folder 'app/api/**' should not depend on files in folder 'app/database/**'
        Because:  the API reaches storage through services
        Compiled: 'app/api/**' = /\\Aapp\\/api(?:\\/.*)?\\z/
                  'app/database/**' = /\\Aapp\\/database(?:\\/.*)?\\z/

        1. File dependency violation
           File 'app/api/request.rb' depends on forbidden file 'app/database/store.rb'.
           app/api/request.rb:1:1 -> app/database/store.rb   require_relative '../database/store'

      #{closing_note}
    TEXT
  end

  %i[imports imports_and_constants].each do |mode|
    it "locates both forbidden imports on the same line in #{mode} mode" do
      @root.join('app/api/request.rb').write(
        "require_relative '../database/store'; require_relative '../database/store'"
      )
      rule = files.in_folder('app/api/**').should_not.depend_on_files.in_folder('app/database/**')
      options = ArchUnit::CheckOptions.new(dependency_analysis: mode)

      expect(failure(rule, options)).to include(
        'Found 1 architecture violation:',
        "app/api/request.rb:1:1 -> app/database/store.rb   require_relative '../database/store'",
        "app/api/request.rb:1:39 -> app/database/store.rb   require_relative '../database/store'"
      )
    end
  end

  it 'aligns every line of a multi-line reason under the first' do
    rule = files.in_folder('app/api/**').should_not.depend_on_files.in_folder('app/database/**')
                .because("the API reaches storage through services\nsee ADR 7")

    expect(failure(rule)).to include(
      "\n  Because:  the API reaches storage through services\n            see ADR 7\n  Compiled: "
    )
  end

  it 'states the cycle path, then locates every edge of it' do
    expect(failure(files.in_folder('app/**').should.have_no_cycles)).to eq(<<~TEXT.chomp)
      Found 1 architecture violation:

        Rule:     files in folder 'app/**' should have no cycles
        Compiled: 'app/**' = /\\Aapp(?:\\/.*)?\\z/

        1. Circular dependency detected
           Cycle: app/api/request.rb -> app/database/store.rb -> app/api/request.rb.
           app/api/request.rb:1:1 -> app/database/store.rb   require_relative '../database/store'
           app/database/store.rb:1:1 -> app/api/request.rb   require_relative '../api/request'

      #{closing_note}
    TEXT
  end

  it 'states the layer edge as before, then where each reference is' do
    rule = ArchUnit.project_layers(@root)
                   .layer('api').defined_by('app/api/**')
                   .layer('database').defined_by_folder('app/database/**')
                   .where_layer('database').may_not_depend_on_layers('api')

    expect(failure(rule)).to eq(<<~TEXT.chomp)
      Found 1 architecture violation:

        Rule:     layer 'api' defined by 'app/api/**' and layer 'database' defined by folder 'app/database/**', where 'database' may not depend on 'api'
        Compiled: 'app/api/**' = /\\Aapp\\/api(?:\\/.*)?\\z/
                  'app/database/**' = /\\Aapp\\/database(?:\\/.*)?\\z/

        1. Layer dependency violation
           Layer 'database' depends on forbidden layer 'api' via 'app/database/store.rb' -> 'app/api/request.rb'.
           app/database/store.rb:1:1 -> app/api/request.rb   require_relative '../api/request'

      #{closing_note}
    TEXT
  end

  it 'states the slice edge as before, then where each reference is' do
    rule = ArchUnit.project_slices(@root).defined_by('app/(**)/')
                   .should_not.contain_dependency('api', 'database')

    expect(failure(rule)).to eq(<<~TEXT.chomp)
      Found 1 architecture violation:

        Rule:     slices defined by 'app/(**)/' should not contain dependency from 'api' to 'database'
        Compiled: 'app/(**)/' = /app\\/([^\\/]+)\\//

        1. Slice dependency violation
           Slice 'api' depends on forbidden slice 'database'.
           app/api/request.rb:1:1 -> app/database/store.rb   require_relative '../database/store'

      #{closing_note}
    TEXT
  end

  it 'prints the plain subject of a metric violation' do
    rule = ArchUnit.metrics(@root).in_folder('app/**').count.method_count.should_be_below(2)

    expect(failure(rule)).to eq(<<~TEXT.chomp)
      Found 1 architecture violation:

        Rule:     classes in folder 'app/**' should have method_count below 2
        Compiled: 'app/**' = /\\Aapp(?:\\/.*)?\\z/

        1. Metric threshold violation
           Metric subject 'app/models/user.rb:User' has method_count=2; expected below 2.

      #{closing_note}
    TEXT
  end

  it 'states a class rule and the declaration that does not accept the call' do
    signature = ArchUnit::MethodSignature.new(name: :call, keywords: [:id])
    rule = ArchUnit.project_classes(@root).with_constant_name('Request')
                   .should.declare_method(signature)

    expect(failure(rule)).to eq(<<~TEXT.chomp)
      Found 1 architecture violation:

        Rule:     classes with constant name 'Request' should declare instance method 'call' accepting 0 positional and keywords [id]

        1. Declared signature violation
           Request#call expects a declaration accepting 0 positional and keywords [id] (block: any): incompatible signature. Source: app/api/request.rb:4:7.

      #{closing_note}
    TEXT
  end

  it 'explains an empty selection without the closing note' do
    expect(failure(files.in_folder('app/servcies/**').should.have_no_cycles)).to eq(<<~TEXT.chomp)
      Found 1 architecture violation:

        Rule:     files in folder 'app/servcies/**' should have no cycles
        Compiled: 'app/servcies/**' = /\\Aapp\\/servcies(?:\\/.*)?\\z/

        1. Empty test: no file matches 'app/servcies/**' (the files this rule checks), so it checks nothing.
           This check is deliberate: a rule that selects no files always passes and protects nothing.
           Usually the pattern has a typo, or the files were moved or renamed.
           If the selection is meant to be empty, or you have another clear reason, you can turn this check off with ArchUnit::CheckOptions.new(allow_empty_tests: true).
    TEXT
  end

  it 'joins the patterns of an empty layer with or, since each one is enough' do
    rule = ArchUnit.project_layers(@root)
                   .layer('api').defined_by('app/api/**')
                   .layer('jobs').defined_by('app/jobs/**').layer('jobs').defined_by('lib/jobs/**')
                   .where_layer('jobs').may_not_depend_on_layers('api')

    expect(failure(rule)).to include(
      "1. Empty test: no file matches 'app/jobs/**' or 'lib/jobs/**' (the files this rule " \
      'checks), so it checks nothing.'
    )
  end

  it 'names each empty class selection and keeps metric class selections in class words' do
    signature = ArchUnit::MethodSignature.new(name: :call)
    classes = ArchUnit.project_classes(@root).in_namespace('Missing').descendants_of('Base')
    metric = ArchUnit.metrics(@root).in_folder('app/models/**').for_classes_matching('*Job')

    expect(failure(classes.should.declare_method(signature))).to include(
      "1. Empty test: no class matches namespace 'Missing' and ancestor 'Base' " \
      '(the classes this rule checks), so it checks nothing.',
      'a rule that selects no classes always passes'
    )
    expect(failure(metric.count.method_count.should_be_below(1))).to include(
      "1. Empty test: no class matches 'app/models/**' and '*Job' (the classes this rule " \
      'checks), so it checks nothing.'
    )
  end

  # rubocop:disable-next Metrics/AbcSize, Metrics/MethodLength -- One table covers every terminal.
  def sentences
    metrics = ArchUnit.metrics(@root).in_folder('app/**')
    slices = ArchUnit.project_slices(@root).defined_by_regex(%r{\Aapp/([^/]+)/})
    bare = ArchUnit::NamedCallOptions.new(receiver: :bare)
    signature = ArchUnit::MethodSignature.new(
      name: :build, positional: 1, keywords: %i[id actor], scope: :singleton, block: :declared
    )
    {
      files.should.have_name('*.rb') => "files should have name '*.rb'",
      files.in_path('app/**').should_not.be_in_folder('app/legacy/**', except: ['app/legacy/ok']) =>
        "files in path 'app/**' should not be in folder 'app/legacy/**' except 'app/legacy/ok'",
      files.with_name('*_job.rb').should.be_in_path('app/jobs/**') =>
        "files with name '*_job.rb' should be in path 'app/jobs/**'",
      files.should.have_no_cycles => 'files should have no cycles',
      files.with_name('*_job.rb').should.depend_on_files.in_folder('app/models/**')
           .in_path('app/**') =>
        "files with name '*_job.rb' should only depend on files in folder 'app/models/**' " \
        "and in path 'app/**'",
      files.should_not.depend_on_external_modules.matching('json').matching(%r{\Anet/}) =>
        "files should not depend on external modules matching 'json' or /\\Anet\\//",
      files.should.depend_on_external_modules.matching('json') =>
        "files should only depend on external modules matching 'json'",
      files.should_not.contain_calls_named(%i[eval exec], bare) =>
        "files should not contain calls named 'eval' or 'exec' without an explicit receiver",
      files.should_not.contain_calls_named(:system) =>
        "files should not contain calls named 'system'",
      files.should_not.adhere_to(->(_file) { true }, 'Ruby files are tiny') =>
        "files should not adhere to 'Ruby files are tiny'",
      ArchUnit.project_classes(@root).in_namespace('Api').with_constant_name('Api::Build')
              .should.declare_method(signature) =>
        "classes in namespace 'Api' and with constant name 'Api::Build' should declare singleton " \
        "method 'build' accepting 1 positional and keywords [actor, id] and a block parameter",
      ArchUnit.project_layers(@root).layer('api').defined_by('app/api/**')
              .layer('api').defined_by_folder('app/web').layer('db').defined_by('app/db/**')
              .where_layer('api').may_only_depend_on_layers('db')
              .where_layer('db').may_only_depend_on_layers =>
        "layer 'api' defined by 'app/api/**' or folder 'app/web' and layer 'db' defined by " \
        "'app/db/**', where 'api' may only depend on 'db' and 'db' may not depend on any " \
        'other layer',
      ArchUnit.project_layers(@root).layer('api').defined_by('app/api/**') =>
        "layer 'api' defined by 'app/api/**'",
      ArchUnit.project_classes(@root).should
              .declare_method(ArchUnit::MethodSignature.new(name: :x)) =>
        "classes should declare instance method 'x' accepting 0 positional and keywords []",
      slices.should_not.contain_dependency('api', 'database') =>
        'slices defined by regex /\\Aapp\\/([^\\/]+)\\// should not contain dependency from ' \
        "'api' to 'database'",
      ArchUnit.project_slices(@root).should.ignoring_orphan_slices
              .adhere_to_diagram("@startuml\n@enduml\n") =>
        'slices should adhere to an inline diagram, ignoring orphan slices',
      ArchUnit.project_slices(@root).should.ignoring_orphan_slices.ignoring_external_slices
              .adhere_to_diagram_in_file('docs/slices.puml') =>
        "slices should adhere to diagram 'docs/slices.puml', ignoring orphan slices and external " \
        'slices',
      metrics.count.method_count.should_be_above_or_equal(1) =>
        "classes in folder 'app/**' should have method_count above or equal to 1",
      metrics.count.lines_of_code.should_satisfy(->(value, _info) { value < 500 }) =>
        "files in folder 'app/**' should have lines_of_code satisfying the given predicate",
      metrics.custom_metric('members', 'member count', ->(info) { info.methods.length })
             .should_satisfy(->(value, _info) { value >= 0 }) =>
        "classes in folder 'app/**' should have members (member count) satisfying the given " \
        'predicate',
      metrics.distance.not_in_zone_of_uselessness =>
        "files in folder 'app/**' should not be in the zone of uselessness"
    }
  end

  it 'describes every terminal rule in one sentence with its patterns as written' do
    sentences.each do |rule, sentence|
      expect(rule.archunit_rule_description.sentence).to eq(sentence)
    end
    options = ArchUnit::PresetOptions.new(project_locator: @root)
    preset = ArchUnit.architecture_preset(:layered, options)
    expect(preset.archunit_rule_description.sentence).to start_with(
      "layered architecture preset: layer 'presentation' defined by 'app/api/**'"
    )
  end

  it 'leaves a rule_description of a custom Checkable alone' do
    custom = Class.new do
      include ArchUnit::Checkable

      def initialize(violations) = @violations = violations
      def rule_description = 'services must be small'

      private

      def perform_check(_options) = @violations
    end
    failing = custom.new([ArchUnit::Common::Assertion::EmptyTestViolation.new(filters: [])])

    expect(ArchUnit::Testing.result_for(custom.new([]))).to be_passed
    expect(ArchUnit::Testing.result_for(failing).message).not_to include('Rule:')
  end

  it 'compiles only glob patterns, once each, and describes custom Checkables with nothing' do
    rule = files.in_folder('app/**').should_not.depend_on_files.in_folder('app/**')
                .with_name(/_spec\.rb\z/).with_name('index.rb')
    custom = Class.new { include ArchUnit::Checkable }.new

    expect(rule.archunit_rule_description.compiled_patterns.map(&:first)).to eq(['app/**'])
    expect(custom.archunit_rule_description).to be_nil
    expect(ArchUnit.project_layers(@root).archunit_rule_description).to be_nil
  end
end
