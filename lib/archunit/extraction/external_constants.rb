# frozen_string_literal: true

require_relative 'locked_gems'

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
      private_constant :GEM_CONSTANTS, :GEM_FAMILIES

      # @param root [Pathname, nil] the project root
      def self.load(root)
        new(LockedGems.load(root).remote)
      end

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
