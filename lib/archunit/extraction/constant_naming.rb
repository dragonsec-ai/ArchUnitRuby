# frozen_string_literal: true

module ArchUnit
  module Extraction
    # Zeitwerk's file naming convention, read from paths only: below an autoload root, the file
    # app/models/billing/invoice.rb defines Billing::Invoice. Roots are recognized by shape (a lib
    # directory, app/<kind> and app/<kind>/concerns, at any depth, so packs and engines count) and
    # names compare without case or underscores, so activitypub/ matches ActivityPub.
    module ConstantNaming
      TEST_DIRECTORIES = %w[spec test].freeze
      private_constant :TEST_DIRECTORIES

      module_function

      # @param source [String] project-relative path
      # @return [Array<String>] the loosely written constants the file can define
      def file_constants(source)
        parts = source.delete_suffix('.rb').split('/')
        return [] if parts.length < 2 || test_source?(source)

        (1...parts.length).filter_map do |length|
          loose(parts.drop(length)) if root?(parts.take(length))
        end
      end

      # @param constants [Array<String>] file_constants of one file
      # @param name [String] a qualified constant name
      # @return [Integer] how many leading names of the constant the file names; 0 for none
      def naming_depth(constants, name)
        return 0 if constants.empty?

        parts = name.split('::')
        parts.length.downto(1).find { |length| constants.include?(loose(parts.take(length))) } || 0
      end

      def test_source?(source)
        directories = source.split('/')
        file = directories.pop
        directories.intersect?(TEST_DIRECTORIES) || file.end_with?('_spec.rb', '_test.rb')
      end

      def root?(directories)
        directories.last == 'lib' || directories[-2] == 'app' ||
          (directories.last == 'concerns' && directories[-3] == 'app')
      end

      def loose(parts)
        parts.map { |part| part.downcase.delete('_') }.join('::')
      end
      private_class_method :root?, :loose
    end
    private_constant :ConstantNaming
  end
end
