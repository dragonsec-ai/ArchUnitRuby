# frozen_string_literal: true

require 'prism'

RSpec.describe ArchUnit::Common::Extraction::SourceColumn do
  def column(source)
    described_class.of(Prism.parse(source).value.statements.body.last.location)
  end

  it 'counts characters, not bytes, as editors do' do
    expect(column("require 'x'")).to eq(1)
    expect(column("x = 'é'; require 'x'")).to eq(10)
    expect(column("# encoding: iso-8859-1\nx = 'caf\xE9'; require 'x'".b)).to eq(13)
    expect(column("x = 'é'\n  require 'x'")).to eq(3)
  end

  it 'does not count a byte order mark' do
    expect(column("﻿require 'x'")).to eq(1)
    expect(column("﻿x = 'é'; require 'x'")).to eq(10)
    expect(column("﻿x = 1\nrequire 'x'")).to eq(1)
  end

  it 'reads only the line the location is on, so long non-ASCII files stay linear' do
    line = instance_double(Prism::Location, start_line: 2, start_line_slice: "x = 'é'; ")
    first = instance_double(Prism::Location, start_line: 1,
                                             start_line_slice: "\uFEFFx = 'é'; ")

    expect(described_class.of(line)).to eq(10)
    expect(described_class.of(first)).to eq(10)
  end

  it 'locates named calls and parse errors the same way' do
    visitor = ArchUnit::Extraction.const_get(:NamedCallVisitor).new('a.rb')
    visitor.visit(Prism.parse("x = 'é'; Store.delete_all").value)

    expect(visitor.calls.map { |call| [call.name, call.column] }).to eq([['delete_all', 16]])
    expect { ArchUnit::SourceParseError.validate!(Prism.parse("x = 'é'; )"), path: 'a.rb') }
      .to raise_error(ArchUnit::SourceParseError) do |error|
        expect(error.diagnostics.first.column).to eq(10)
      end
  end
end
