module Brain
  module Extensions
    # Fontes as an extension reaches it (G-03, spec/07 §7). Fontes is the Core's, and changing what is read is the present
    # owner's; the one thing an extension does there is list a door's own sources (spec/06 §7): the opportunity door's
    # root folder (`drive`) and each one-pager it registers (`drive-doc`), in any presence, while that door is open.
    module Sources
      # A source as an extension sees it.
      Source = Data.define(:kind, :key, :enabled)

      # Lists `door`'s source of `kind` under `key`, as the extension acting now, which must be the door's, inside a command
      # of its own (R5, Brain::Extensions.authorize_write; Source.list_for_door). A source already listed under that kind
      # and key is answered as it is: never re-pointed, never turned back on.
      def self.list_for_door(door, kind:, key:)
        source = ::Source.list_for_door(door, kind:, key:, extension: ::Current.acting_extension)
        Source.new(kind: source.kind, key: source.key, enabled: source.enabled)
      end
    end
  end
end
