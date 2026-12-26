# frozen_string_literal: true

require 'fileutils'
require 'pathname'
require 'tmpdir'

RSpec.describe ArchUnit::Extraction, '.enumerate_source_files' do
  around do |example|
    Dir.mktmpdir('archunit-source-files') do |directory|
      @project_root = Pathname.new(directory).realpath
      example.run
    end
  end

  def create_file(relative_path, contents = '# fixture')
    path = @project_root.join(relative_path)
    FileUtils.mkdir_p(path.dirname)
    path.write(contents)
    path
  end

  it 'returns sorted, normalized, project-relative Ruby paths' do
    create_file('root.rb')
    create_file('lib/zeta.rb')
    create_file('lib/domain/alpha.rb')

    files = described_class.enumerate_source_files(@project_root)

    expect(files).to eq(['lib/domain/alpha.rb', 'lib/zeta.rb', 'root.rb'])
    expect(files).to be_frozen
    expect(files).to all(be_frozen)
  end

  it 'includes application, test, and specification Ruby sources' do
    create_file('app/service.rb')
    create_file('spec/service_spec.rb')
    create_file('test/service_test.rb')

    expect(described_class.enumerate_source_files(@project_root)).to contain_exactly(
      'app/service.rb',
      'spec/service_spec.rb',
      'test/service_test.rb'
    )
  end

  it 'excludes build output, dependencies, VCS metadata, and caches at the project root' do
    %w[.bundle .cache .git .hg .ruby-lsp .svn .yardoc node_modules build coverage dist log pkg
       tmp vendor].each do |directory|
      create_file("#{directory}/ignored.rb")
    end
    create_file('lib/included.rb')

    expect(described_class.enumerate_source_files(@project_root)).to eq(['lib/included.rb'])
  end

  it 'excludes dot folders, node_modules and vendor/bundle at any depth' do
    tool_folders = %w[.bundle .cache .git .hg .ruby-lsp .svn .yardoc node_modules vendor/bundle]
    tool_folders.each { |directory| create_file("engines/shop/#{directory}/ignored.rb") }
    create_file('engines/shop/lib/shop.rb')

    expect(described_class.enumerate_source_files(@project_root))
      .to eq(['engines/shop/lib/shop.rb'])
  end

  it 'analyses domain folders named like tool folders below the project root' do
    nested = %w[app/models/vendor/contract.rb app/models/build/artifact.rb
                app/services/log/writer.rb lib/myapp/coverage/policy.rb lib/myapp/dist/packager.rb
                lib/gitlab/ci/build/step.rb app/models/tmp/upload.rb lib/myapp/pkg/archive.rb]
    nested.each { |path| create_file(path) }
    create_file('vendor/gems/ignored.rb')

    expect(described_class.enumerate_source_files(@project_root)).to match_array(nested)
  end

  it 'does not exclude source directories whose names only contain an excluded name' do
    create_file('lib/vendorized/client.rb')
    create_file('lib/tmp_source/generated.rb')
    create_file('lib/builders/report.rb')

    expect(described_class.enumerate_source_files(@project_root)).to contain_exactly(
      'lib/builders/report.rb',
      'lib/tmp_source/generated.rb',
      'lib/vendorized/client.rb'
    )
  end

  it 'supports custom directory and file exclusion globs' do
    create_file('lib/generated/client.rb')
    create_file('lib/domain/generated_model.rb')
    create_file('lib/domain/service.rb')

    files = described_class.enumerate_source_files(
      @project_root,
      exclude_patterns: ['lib/generated/**', '**/*_model.rb']
    )

    expect(files).to eq(['lib/domain/service.rb'])
  end

  it 'treats an explicit empty exclusion list as an override of the defaults' do
    create_file('vendor/dependency.rb')

    expect(
      described_class.enumerate_source_files(@project_root, exclude_patterns: [])
    ).to eq(['vendor/dependency.rb'])
  end

  it 'normalizes and deduplicates custom exclusions without mutating the caller' do
    create_file('generated/hidden.rb')
    create_file('lib/source.rb')
    patterns = ['generated\\', 'generated']

    expect(
      described_class.enumerate_source_files(@project_root, exclude_patterns: patterns)
    ).to eq(['lib/source.rb'])
    expect(patterns).to eq(['generated\\', 'generated'])
  end

  it 'distinguishes root-anchored patterns from basename patterns' do
    create_file('vendor/root_dependency.rb')
    create_file('nested/vendor/nested_dependency.rb')

    expect(
      described_class.enumerate_source_files(@project_root, exclude_patterns: ['/vendor'])
    ).to eq(['nested/vendor/nested_dependency.rb'])
    expect(
      described_class.enumerate_source_files(@project_root, exclude_patterns: ['vendor'])
    ).to be_empty
  end

  it 'ignores non-Ruby files and case-mismatched extensions' do
    create_file('lib/service.rb')
    create_file('lib/README.md')
    create_file('lib/native.so')
    create_file('lib/legacy.RB')

    expect(described_class.enumerate_source_files(@project_root)).to eq(['lib/service.rb'])
  end

  it 'returns an empty immutable list when a project has no Ruby files' do
    create_file('README.md')

    files = described_class.enumerate_source_files(@project_root)

    expect(files).to eq([])
    expect(files).to be_frozen
  end

  it 'accepts a string-like Pathname root' do
    create_file('lib/service.rb')

    expect(described_class.enumerate_source_files(@project_root)).to eq(['lib/service.rb'])
  end

  it 'rejects invalid roots as user errors' do
    file = create_file('not-a-directory.rb')

    expect { described_class.enumerate_source_files('') }
      .to raise_error(ArchUnit::UserError, 'project_root must be a non-empty path')
    expect { described_class.enumerate_source_files(@project_root.join('missing')) }
      .to raise_error(ArchUnit::UserError, 'project_root must be an existing directory')
    expect { described_class.enumerate_source_files(file) }
      .to raise_error(ArchUnit::UserError, 'project_root must be an existing directory')
  end

  it 'rejects invalid custom exclusion collections' do
    expect do
      described_class.enumerate_source_files(@project_root, exclude_patterns: 'vendor')
    end.to raise_error(
      ArchUnit::UserError, 'exclude_patterns must be an Array of non-empty Strings'
    )

    expect do
      described_class.enumerate_source_files(@project_root, exclude_patterns: [''])
    end.to raise_error(
      ArchUnit::UserError, 'exclude_patterns must be an Array of non-empty Strings'
    )

    expect do
      described_class.enumerate_source_files(@project_root, exclude_patterns: ['/'])
    end.to raise_error(
      ArchUnit::UserError, 'exclude_patterns must be an Array of non-empty Strings'
    )
  end

  it 'wraps filesystem failures as technical errors' do
    allow(Dir).to receive(:children).and_raise(Errno::EACCES, @project_root.to_s)

    expect { described_class.enumerate_source_files(@project_root) }
      .to raise_error(ArchUnit::TechnicalError, /could not enumerate Ruby source files/)
  end

  it 'reads each included entry status once, without a second traversal metadata pass' do
    source = create_file('lib/source.rb')
    directory = source.dirname.to_s
    allow(File).to receive(:lstat).and_call_original
    expect(File).to receive(:lstat).with(source.to_s).once.and_call_original
    expect(File).to receive(:lstat).with(directory).once.and_call_original

    expect(described_class.enumerate_source_files(@project_root)).to eq(['lib/source.rb'])
  end

  it 'constructs child identifiers without repeated relative-path calculations' do
    create_file('lib/nested/source.rb')
    expect_any_instance_of(Pathname).not_to receive(:relative_path_from)

    expect(described_class.enumerate_source_files(@project_root)).to eq(['lib/nested/source.rb'])
  end

  it 'does not open or stat descendants of an excluded tree' do
    create_file('vendor/deep/hidden.rb')
    create_file('keep.rb')
    allow(Dir).to receive(:children).and_call_original
    allow(File).to receive(:lstat).and_call_original
    expect(Dir).not_to receive(:children).with(@project_root.join('vendor').to_s, any_args)
    expect(File).not_to receive(:lstat).with(@project_root.join('vendor/deep').to_s)
    expect(File).not_to receive(:lstat).with(@project_root.join('vendor/deep/hidden.rb').to_s)

    expect(described_class.enumerate_source_files(@project_root)).to eq(['keep.rb'])
  end

  it 'exposes a frozen default exclusion vocabulary' do
    expect(described_class::DEFAULT_EXCLUDED_DIRECTORIES).to include(
      '.git',
      '.bundle',
      '**/vendor/bundle',
      '/coverage',
      '/pkg',
      '/tmp',
      '/vendor'
    )
    expect(described_class::DEFAULT_EXCLUDED_DIRECTORIES).to be_frozen
  end
end
