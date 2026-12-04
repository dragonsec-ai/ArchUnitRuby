# frozen_string_literal: true

require_relative '../common/identifier_text'

module ArchUnit
  module CLI
    # Lossless evidence and identity without changing the existing ASCII payload.
    # @api private
    module NamedCallPayload
      def self.fields(name)
        return { name: } if name.ascii_only?

        # Tag every non-ASCII name, including UTF-8. Old baselines could not
        # distinguish a UTF-8 identifier from the transcoding of another name.
        {
          name: Common::IdentifierText.utf8(name),
          name_encoding: name.encoding.name,
          name_bytes: name.unpack1('H*')
        }
      end
    end
  end
end
