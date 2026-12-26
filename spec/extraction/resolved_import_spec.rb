# frozen_string_literal: true

RSpec.describe ArchUnit::Extraction::ResolvedImport do
  subject(:resolved_import) do
    described_class.new(
      module_name: '../support',
      import_kind: :require_relative,
      line_number: 7,
      resolved_path: 'C:\\project\\lib\\support.rb'
    )
  end

  it 'stores normalized immutable import data' do
    expect(resolved_import).to have_attributes(
      module_name: '../support',
      import_kind: :require_relative,
      line_number: 7,
      resolved_path: 'C:/project/lib/support.rb'
    )
    expect(resolved_import).to be_frozen
    expect(resolved_import.module_name).to be_frozen
    expect(resolved_import.resolved_path).to be_frozen
  end

  it 'locates the import call by column and source text' do
    text = +"require_relative '../support'"
    import = described_class.new(
      module_name: '../support', import_kind: :require_relative, line_number: 7, column: 3, text:
    )
    text.replace('changed')

    expect(import).to have_attributes(column: 3, text: "require_relative '../support'")
    expect(import.text).to be_frozen
    [{ column: 0 }, { column: '3' }, { text: :require }].each do |invalid|
      expect do
        described_class.new(module_name: 'json', import_kind: :require, line_number: 1, **invalid)
      end.to raise_error(ArgumentError, /column must be nil or a positive Integer/)
    end
  end

  it 'leaves column and text out of equality, hash and to_h, as in 1.2' do
    located = described_class.new(
      module_name: '../support', import_kind: :require_relative, line_number: 7,
      resolved_path: 'C:\\project\\lib\\support.rb', column: 3,
      text: "require_relative '../support'"
    )

    expect(located).to eq(resolved_import)
    expect(located.hash).to eq(resolved_import.hash)
    expect(located.to_h.keys).to eq(%i[module_name import_kind line_number resolved_path end_line])
    expect(located.with(line_number: 8)).to have_attributes(line_number: 8, column: 3)
    expect(Marshal.load(Marshal.dump(located)))
      .to have_attributes(column: 3, text: "require_relative '../support'")
  end

  it 'permits an unresolved import' do
    import = described_class.new(
      module_name: 'unknown_library',
      import_kind: :require,
      line_number: 1
    )

    expect(import.resolved_path).to be_nil
  end

  it 'rejects invalid fields' do
    expect do
      described_class.new(module_name: '', import_kind: :require, line_number: 1)
    end.to raise_error(ArgumentError, /module_name/)

    expect do
      described_class.new(module_name: 'json', import_kind: :import, line_number: 1)
    end.to raise_error(ArgumentError, /unknown import kind/)

    expect do
      described_class.new(module_name: 'json', import_kind: :require, line_number: 0)
    end.to raise_error(ArgumentError, /line_number/)

    expect do
      described_class.new(
        module_name: 'json', import_kind: :require, line_number: 1, resolved_path: ''
      )
    end.to raise_error(ArgumentError, /resolved_path/)
  end
end
