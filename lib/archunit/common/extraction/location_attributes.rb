# frozen_string_literal: true

module ArchUnit
  module Common
    module Extraction
      # Where a Data value is written in source, kept beside its members for failure messages.
      # Equality, `hash`, `to_h` and reports ignore it, so values compare and serialize as in
      # 1.2; `with` and Marshal keep it. An including value returns these keywords from its
      # private `location_attributes`, and its `initialize` accepts them.
      # @api private
      module LocationAttributes
        # Like `Data#with`, and keeps the location attributes.
        def with(**changes)
          return self if changes.empty?

          self.class.new(**location_attributes, **to_h, **changes)
        end

        # Marshal would otherwise restore the attributes after `Data` froze the value.
        def marshal_dump
          [to_h, location_attributes]
        end

        def marshal_load(dumped)
          members, locations = dumped
          initialize(**members, **locations)
        end
      end
    end
  end
end
