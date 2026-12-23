# The kind of an original, and the memory bank it goes to (H-04). The kind comes from the file's name, deterministically,
# as Brain 2's rawsort.classify did: the note pattern, the snapshot prefix, then the extension. Reading the content may
# show another kind, and reclassifying says so (Brain 2's `raw archive --type`).
#
# Routing is never the LLM's (spec/05 §2): conversations always go to the memory bank, where facts are extracted, and
# only a document marked as reference (a playbook, a guide, a book) goes to the knowledge bank, stored as written.
module Original::Classifiable
  extend ActiveSupport::Concern

  KINDS = %w[ slack meetings documents videos artifacts notes images connectors github misc ].freeze

  # The source a snapshot came from decides its kind; every kind's name is a prefix of its own too.
  SNAPSHOT_PREFIXES = KINDS.index_with(&:itself).merge(
    "jira" => "connectors", "gmail" => "connectors", "gcal" => "connectors", "drive" => "connectors",
    "databricks" => "connectors", "granola" => "meetings"
  ).freeze

  VIDEO_EXTENSIONS = %w[ .mp4 .mov .m4v .mkv .webm .avi .m4a .mp3 .wav .aac .ogg .flac ].freeze
  IMAGE_EXTENSIONS = %w[ .png .jpg .jpeg .gif .webp .heic .svg .tiff .bmp ].freeze
  DOCUMENT_EXTENSIONS = %w[ .pdf .doc .docx .ppt .pptx .xls .xlsx .odt .rtf .txt .md .csv .key .pages .numbers ].freeze
  TRANSCRIPT_EXTENSIONS = %w[ .vtt .srt ].freeze
  HTML_EXTENSIONS = %w[ .html .htm ].freeze

  NOTE = /-\d{4}-\d{2}-\d{2}-note(?:-\d+)?\.md\z/
  # A Drive or Meet folder listing, not a transcript: it stays with the connectors.
  LISTING = /-(?:pasta|listagem)-|-gravacoes-\d{4}-\d{2}-\d{2}T/i

  REFERENCE_KINDS = %w[ documents ].freeze

  included do
    acts :reclassified, as: :fact, opposite: :reclassified, undo: ->(event, **provenance) { reclassify(**event.particulars["before"].symbolize_keys, **provenance) }

    validates :kind, inclusion: { in: KINDS }
    validate :reference_only_for_documents
  end

  class_methods do
    def classify(filename)
      name = filename.to_s.downcase
      extension = File.extname(name)
      prefix = name.split("-", 2).first

      if name.empty? || name.start_with?(".")
        "misc"
      elsif NOTE.match?(name)
        "notes"
      elsif SNAPSHOT_PREFIXES.key?(prefix)
        meet_transcript?(name, prefix, extension) ? "meetings" : SNAPSHOT_PREFIXES[prefix]
      else
        kind_of_extension(extension)
      end
    end

    private
      def meet_transcript?(name, prefix, extension)
        prefix == "drive" && name.include?("-meet-") && extension.in?(%w[ .md .txt ] + TRANSCRIPT_EXTENSIONS) && !LISTING.match?(name)
      end

      def kind_of_extension(extension)
        case extension
        when *TRANSCRIPT_EXTENSIONS then "meetings"
        when *VIDEO_EXTENSIONS then "videos"
        when *HTML_EXTENSIONS then "artifacts"
        when *IMAGE_EXTENSIONS then "images"
        when *DOCUMENT_EXTENSIONS then "documents"
        else "misc"
        end
      end

      def known_kind(verb, kind)
        if kind.in?(KINDS)
          kind
        else
          raise refusal(verb, :kind_invalid, field: :kind, value: kind, kinds: KINDS.join(", "))
        end
      end
  end

  def memory_bank
    reference? ? "knowledge" : "memory"
  end

  # Its own inverse: reclassifying back to the `before` it records.
  def reclassify(kind: self.kind, reference: self.reference, prov: nil, source: nil, occurred_on: nil)
    refuse_to(:reclassified, :kind_invalid, field: :kind, value: kind, kinds: KINDS.join(", ")) unless kind.in?(KINDS)
    before = classification
    assign_attributes(kind:, reference:)

    if changed?
      transaction do
        save!
        track_event :reclassified, particulars: { before:, after: classification }, prov:, source:, occurred_on:
      end
    end
  end

  def fields_now = classification.as_json

  private
    def classification
      { kind:, reference: }
    end

    def reference_only_for_documents
      errors.add(:reference, :documents_only) if reference? && REFERENCE_KINDS.exclude?(kind)
    end
end
