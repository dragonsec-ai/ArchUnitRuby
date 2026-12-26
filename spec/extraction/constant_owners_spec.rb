# frozen_string_literal: true

require 'fileutils'
require 'pathname'
require 'tmpdir'

RSpec.describe ArchUnit::Extraction, 'constant owners' do
  let(:options) { ArchUnit::CheckOptions.new(dependency_analysis: :imports_and_constants) }

  around do |example|
    Dir.mktmpdir('archunit-owners') do |directory|
      @root = Pathname.new(directory).realpath
      described_class.clear_graph_cache
      example.run
      described_class.clear_graph_cache
    end
  end

  def source(path, contents)
    file = @root.join(path)
    FileUtils.mkdir_p(file.dirname)
    file.write(contents)
  end

  def lockfile(*gems, path_gems: [])
    local = path_gems.map { |gem| "    #{gem} (0.1)\n" }.join
    remote = gems.map { |gem| "    #{gem} (1.0)\n" }.join
    source('Gemfile.lock', "PATH\n  remote: engines/local\n  specs:\n#{local}\n" \
                           "GEM\n  remote: https://rubygems.org/\n  specs:\n#{remote}\n" \
                           "PLATFORMS\n  ruby\n\nDEPENDENCIES\n  rails (~> 8.0)\n")
  end

  def targets(path, profile: nil)
    described_class.extract_graph(@root, options:, profile:)
                   .select { |edge| edge.source == path && edge.target != path }.map(&:target)
  end

  it 'gives a constant reopened in a nested file to the file named for it' do
    source('app/models/user.rb', 'class User < ApplicationRecord; end')
    source('app/models/user/preferences.rb', 'class User; class Preferences; end; end')
    source('lib/patches/user_patch.rb', 'class User; def patched? = true; end')
    source('lib/infra/user_export.rb', 'module Infra; class Export; def rows = User.all; end; end')

    expect(targets('lib/infra/user_export.rb')).to eq(['app/models/user.rb'])
  end

  it 'names files below lib, app/<kind> and concerns at any depth, ignoring case and underscores' do
    source('packs/billing/app/models/billing/invoice.rb', 'module Billing; class Invoice; end; end')
    source('packs/billing/lib/billing.rb', 'module Billing; def self.setup = nil; end')
    source('app/lib/activitypub/activity.rb', 'module ActivityPub; class Activity; end; end')
    source('app/models/concerns/auditable.rb', 'module Auditable; def audit = nil; end')
    source('lib/reopen.rb', <<~RUBY)
      module Billing; class Invoice; def total = 0; end; def self.reset = nil; end
      module ActivityPub; class Activity; def type = nil; end; end
      module Auditable; def log = nil; end
    RUBY
    source('app/api/request.rb', 'Billing::Invoice; Billing; ActivityPub::Activity; Auditable')

    expect(targets('app/api/request.rb')).to contain_exactly(
      'packs/billing/app/models/billing/invoice.rb', 'packs/billing/lib/billing.rb',
      'app/lib/activitypub/activity.rb', 'app/models/concerns/auditable.rb'
    )
  end

  it 'gives an unnamed namespace to the only file whose body does more than nest declarations' do
    source('app/jobs/base.rb', 'module Jobs; def self.enqueue(name) = name; class Base; end; end')
    source('app/jobs/regular/notify.rb', 'module Jobs; class Notify < ::Jobs::Base; end; end')
    source('app/jobs/scheduled/clean.rb', "module Jobs; class Clean < Base; end; LIMIT = 5; end\n")
    source('app/models/topic.rb', 'class Topic; def notify = Jobs.enqueue(:notify); end')
    source('app/models/post.rb', 'class Post; def kind = Jobs::Notify; end')

    expect(targets('app/models/topic.rb')).to eq(['app/jobs/base.rb'])
    expect(targets('app/models/post.rb')).to eq(['app/jobs/regular/notify.rb'])
  end

  it 'never lets a test file take a constant from production code' do
    source('lib/setup/billing_setup.rb', 'module Billing; def self.mode = :live; end')
    source('spec/support/billing.rb', 'module Billing; def self.mode = :test; end')
    source('test/billing_test.rb', 'module Billing; def self.check = nil; end')
    source('app/api/request.rb', 'Billing.mode')

    expect(targets('app/api/request.rb')).to eq(['lib/setup/billing_setup.rb'])
  end

  it 'keeps two substantive unnamed declarations ambiguous' do
    source('lib/one.rb', 'module Shared; def self.a = 1; end')
    source('lib/two.rb', 'module Shared; def self.b = 2; end')
    source('app/api/request.rb', 'Shared.a')
    profile = ArchUnit::Extraction::ExtractionProfile.new

    expect(targets('app/api/request.rb', profile:)).to be_empty
    expect(profile.counters).to include(ambiguous_constant_references: 1)
  end

  it 'does not treat a reopened Ruby or locked gem constant as a project dependency' do
    lockfile('activerecord', 'railties', 'actionpack', 'sidekiq')
    source('lib/core_ext/string_ext.rb', 'class String; def shout = upcase; end')
    source('config/initializers/active_record.rb', 'class ActiveRecord::Base; def self.x = 1; end')
    source('lib/rails/engine_patch.rb', 'module Rails; class Engine; def patched = 1; end; end')
    source('lib/patches/controller.rb', 'class ActionController::Base; def y = 1; end')
    source('lib/sidekiq_setup.rb', 'module Sidekiq; def self.setup = 1; end')
    source('app/models/sku.rb', <<~RUBY)
      class Sku
        def code = String.new('x').shout
        def base = [ActiveRecord::Base, Rails::Engine, ActionController::Base, Sidekiq]
      end
    RUBY
    profile = ArchUnit::Extraction::ExtractionProfile.new

    expect(targets('app/models/sku.rb', profile:)).to be_empty
    expect(profile.counters[:ambiguous_constant_references]).to eq(0)
  end

  it 'still owns project constants named like a gem or nested in a gem namespace by path' do
    lockfile('activerecord', 'discourse')
    source('lib/discourse.rb', 'class Discourse; class InvalidAccess < StandardError; end; end')
    source('lib/active_record/batch_touching.rb',
           'module ActiveRecord; module BatchTouching; end; end')
    source('app/models/topic.rb', <<~RUBY)
      class Topic
        def guard = raise(Discourse::InvalidAccess)
        def touching = ActiveRecord::BatchTouching
      end
    RUBY

    expect(targets('app/models/topic.rb')).to contain_exactly(
      'lib/discourse.rb', 'lib/active_record/batch_touching.rb'
    )
  end

  it 'reads git sources from gems.locked with Windows line endings' do
    @root.join('gems.locked').binwrite(
      "GIT\r\n  remote: https://example.invalid/stoplight.git\r\n  specs:\r\n    " \
      "stoplight (4.0.0)\r\n\r\nPLATFORMS\r\n  ruby\r\n"
    )
    source('lib/stoplight_setup.rb', 'module Stoplight; def self.setup = 1; end')
    source('app/api/request.rb', 'Stoplight.setup')

    expect(targets('app/api/request.rb')).to be_empty
  end

  it 'reads only remote and git gems from the lockfile, so local path gems stay project code' do
    lockfile('rails', path_gems: ['shop_core'])
    source('lib/setup.rb', 'module ShopCore; def self.boot = 1; end')
    source('app/api/request.rb', 'ShopCore.boot')

    expect(targets('app/api/request.rb')).to eq(['lib/setup.rb'])
  end
end
