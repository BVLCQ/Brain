module Brain
  module Extensions
    # Fontes as an extension reaches it (G-03, spec/07 §7). Fontes is the Core's, and changing what is read is the present
    # owner's; the one thing an extension does there is list a door's own sources (spec/06 §7): the opportunity door's
    # root folder (`drive`) and each one-pager it registers (`drive-doc`), in any presence, while that door is open.
    module Sources
      # A source as an extension sees it.
      Source = Data.define(:kind, :key, :enabled)

      # What was last read of one key: the original that holds it, its text (nil when its file is gone), and when it was read.
      Reading = Data.define(:code, :key, :text, :read_at)

      # What Brain last read of a kind of source, whoever read it (`reads: [sources.read]`, P6-02b): the newest snapshot of each
      # source of that kind that is on, and the newest one an agent took by itself under the kind's name (`gcal-semana`), when no
      # source's is newer. Never one he discarded, nor one of a source he turned off. A source read again with nothing changed
      # keeps its snapshot (G-02), so it was read when Fontes says.
      def self.latest_readings(kind)
        listed = ::Source.where(kind:)
        pulled = listed.where(enabled: true).pluck(:key, :last_pulled_at).to_h
        kept = ::Original.where.not(status: "descartado")
        taken = kept.where(id: kept.where(key: pulled.keys).group(:key).select("MAX(id)")).to_a
        loose = kept.where("key = :kind OR key LIKE :prefix", kind:, prefix: "#{::Original.sanitize_sql_like(kind)}-%").where.not(key: listed.pluck(:key)).order(:id).last
        readings = taken.map { reading(it, [ it.captured_at, pulled[it.key] ].compact.max) }

        readings << reading(loose, loose.captured_at) if loose && readings.none? { it.read_at > loose.captured_at }
        readings.freeze
      end

      def self.reading(original, read_at)
        text = original.file.download.force_encoding(Encoding::UTF_8).scrub if original.file_whole?
        Reading.new(code: original.code, key: original.key, text:, read_at:)
      end
      private_class_method :reading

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
