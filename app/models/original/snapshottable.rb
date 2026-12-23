# Snapshot before use (G-02; Brain 2's snapshot.py): what an agent reads from outside is stored as an original under a
# stable key before anything is drawn from it. A pull whose content is the key's last pull is silence: nothing is
# written. The content is compared without its `_pull:` lines and the blank space around it, so a pull that differs only
# in its header is the same pull. Content seen before under any key is the same bytes, so it finds its original.
#
# A failed pull (empty content) is refused here; recording the source's failure is the Fontes side (spec/07 §1).
module Original::Snapshottable
  extend ActiveSupport::Concern

  EXTENSION = /\A[A-Za-z0-9]{1,10}(?:\.[A-Za-z0-9]{1,10})?\z/
  PULL_LINE = "_pull:"
  # Python's str.splitlines(), which Brain 2 split the content with.
  LINE_BREAK = /\r\n|[\n\r\v\f\x1c-\x1e\u0085\u2028\u2029]/

  class_methods do
    # Snapshots are connectors unless their prefix names another kind (ADR-0006 §5, rawsort.SNAPSHOT_PREFIXES).
    def snapshot(key:, content:, prefix: nil, ext: "md", kind: nil, captured_at: nil, prov: "doc", source: nil)
      refuse_snapshot(:key_required, field: :key) if key.blank?
      refuse_snapshot(:extension_invalid, field: :ext, value: ext) unless EXTENSION.match?(ext.to_s) && !executable_extension?(ext)
      refuse_snapshot(:content_empty, field: :content) if content.blank?

      content_hash = content_hash_of(content)

      # Silence says Brain has this content, so the last pull's file is read before it is said (apps/brain #86). One that is
      # gone is stored again by `capture` when these are its bytes; when only the header differs, this pull is a new one.
      if (last_pull = where(key:).order(:id).last)&.content_hash == content_hash && last_pull.file_whole?
        last_pull
      else
        captured_at ||= Current.time
        prefix = slug(prefix || key.split("-").first, 16)
        filename = "#{prefix}-#{slug(key, 40)}-#{captured_at.in_time_zone(Current.zone).strftime("%Y-%m-%dT%H%M%S")}.#{ext}"
        kind ||= Original::Classifiable::SNAPSHOT_PREFIXES.key?(prefix) ? classify(filename) : "connectors"

        capture io: StringIO.new(content.end_with?("\n") ? content : "#{content}\n"), filename:, kind:, captured_at:, key:,
          content_hash:, origin: "instantaneo", prov:, source:
      end
    end

    # The ways an event names this source: an original stands for every pull kept under its key, whenever it was made.
    def same_source(source)
      original = find_by(code: Codes.parse(source))
      [ source, original&.code, *(where(key: original.key).pluck(:code) if original&.key.present?) ].compact.uniq
    end

    def content_hash_of(content)
      lines = content.split(LINE_BREAK).reject { it.start_with?(PULL_LINE) }
      Digest::SHA256.hexdigest(lines.join("\n").gsub(/\A[[:space:]]+|[[:space:]]+\z/, ""))
    end

    private
      def refuse_snapshot(key, **details)
        raise refusal(:captured, key, **details)
      end

      # The snapshot lands in the owner's browsable originals folder (P-05), where a double-click on a `.command`, a
      # `.bat` or a `.desktop` runs it: an agent, or an unattended run steered by what it read, never writes one there.
      def executable_extension?(ext)
        Original::InFolder::EXECUTABLE_EXTENSIONS.include?(File.extname("snapshot.#{ext}").downcase)
      end

      # Brain 2's util.slugify.
      def slug(text, length)
        Folding.fold(text).gsub(/[^a-z0-9]+/, "-").delete_prefix("-").delete_suffix("-").first(length).delete_suffix("-").presence || "item"
      end
  end
end
