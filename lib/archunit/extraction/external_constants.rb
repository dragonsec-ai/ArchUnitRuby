# frozen_string_literal: true

module ArchUnit
  module Extraction
    # Top-level constants that Ruby or a locked gem defines. A project file that reopens one, such
    # as String in lib/core_ext or ActiveRecord::Base in an initializer, extends it but does not own
    # it, so references to it are not dependencies on that file. Gems are read from the project's
    # Gemfile.lock or gems.locked; the lockfile is parsed as text, never evaluated.
    class ExternalConstants
      # Ruby 4.0 core classes and modules, and the standard library loaded by Bundler or Rails.
      RUBY = %w[
        ArgumentError Array BasicObject Binding Class ClosedQueueError Comparable Complex
        ConditionVariable Data Dir EOFError Encoding EncodingError Enumerable Enumerator Errno
        Exception FalseClass Fiber FiberError File FileTest Float FloatDomainError FrozenError GC
        Hash IO IOError IndexError Integer Interrupt Kernel KeyError LoadError LocalJumpError
        Marshal MatchData Math Method Module Mutex NameError NilClass NoMatchingPatternError
        NoMatchingPatternKeyError NoMemoryError NoMethodError NotImplementedError Numeric Object
        ObjectSpace Pathname Proc Process Queue Ractor Random Range RangeError Rational Refinement
        Regexp RegexpError Ruby RubyVM RuntimeError ScriptError SecurityError Set Signal
        SignalException SizedQueue StandardError StopIteration String Struct Symbol SyntaxError
        SystemCallError SystemExit SystemStackError Thread ThreadError ThreadGroup Time TracePoint
        TrueClass TypeError UnboundMethod UncaughtThrowError UnicodeNormalize Warning
        ZeroDivisionError
        Base64 BigDecimal Benchmark Bundler CGI CSV Date DateTime Delegator DidYouMean Digest ERB
        ErrorHighlight Etc FileUtils Forwardable Gem IPAddr JSON Logger Monitor MonitorMixin Net
        Open3 OpenSSL OpenStruct OptionParser PP Prism Psych RbConfig Ripper SecureRandom
        Shellwords SimpleDelegator Singleton Socket StringIO StringScanner Tempfile Timeout TSort
        URI WeakRef YAML Zlib
      ].to_set.freeze
      # Gems whose top-level constants differ from their names.
      GEM_CONSTANTS = {
        'actionpack' => %w[AbstractController ActionController ActionDispatch],
        'railties' => %w[Rails], 'concurrent-ruby' => %w[Concurrent], 'mime-types' => %w[MIME],
        'kt-paperclip' => %w[Paperclip], 'rubyzip' => %w[Zip], 'ruby-saml' => %w[OneLogin],
        'ruby-progressbar' => %w[ProgressBar], 'cancancan' => %w[CanCan], 'ruby-vips' => %w[Vips]
      }.freeze
      GEM_FAMILIES = { 'aws-sdk-' => 'Aws', 'rspec-' => 'RSpec', 'fog-' => 'Fog' }.freeze
      LOCKFILES = %w[Gemfile.lock gems.locked].freeze
      LOCKED_GEM = /\A {4}([A-Za-z0-9][A-Za-z0-9._-]*) \(/
      MAX_LOCKFILE_LINES = 100_000
      private_constant :GEM_CONSTANTS, :GEM_FAMILIES, :LOCKFILES, :LOCKED_GEM, :MAX_LOCKFILE_LINES

      # @param root [Pathname, nil] the project root
      def self.load(root)
        lockfile = root && LOCKFILES.map { |name| root.join(name) }.find(&:file?)
        new(lockfile ? locked_gems(lockfile) : [])
      end

      # Gems from remote (GEM) and git (GIT) sources. PATH gems are usually the project's own code.
      # Binary mode reads the same lines on every platform, whatever the line endings.
      def self.locked_gems(lockfile)
        section = nil
        lines = File.foreach(lockfile, mode: 'rb').with_index
        lines.each_with_object([]) do |(line, index), gems|
          break gems if index >= MAX_LOCKFILE_LINES

          section = line.strip unless line.start_with?(' ')
          match = LOCKED_GEM.match(line)
          gems << match[1] if match && %w[GEM GIT].include?(section)
        end
      rescue SystemCallError, IOError
        []
      end
      private_class_method :locked_gems

      # @param gems [Array<String>] locked gem names
      def initialize(gems)
        @gem_heads = gems.flat_map { |gem| heads(gem) }.to_set.freeze
      end

      # @param name [String] a qualified constant name without a leading `::`
      def include?(name)
        head = name.split('::', 2).first
        RUBY.include?(head) || @gem_heads.include?(loose(head))
      end

      private

      def heads(gem)
        named = GEM_CONSTANTS.fetch(gem, [])
        family = GEM_FAMILIES.find { |prefix, _| gem.start_with?(prefix) }&.last
        [gem, *named, *family].map { |head| loose(head) }
      end

      def loose(name)
        name.downcase.delete('_.-')
      end
    end
    private_constant :ExternalConstants
  end
end
