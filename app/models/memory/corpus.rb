# What the banks should hold (spec/05 §2): one document per original, decision and win, built from the database,
# which stays the truth. Each document's id is its record's code, its bank comes from the original's kind and
# reference flag (H-04, Original::Classifiable#memory_bank), never from the LLM, and its tags keep Brain 2's vocabulary
# so recall filters and mental models work the same.
#
# An original's text is its extracted text, or its stored file when that file is text. The file is read only inside the
# storage root, and never through a symlink: one planted in place of a stored file is skipped, not followed.
class Memory::Corpus
  Document = Brain::Extensions::MemoryProvider::Document

  # Files whose bytes are their text.
  TEXT_EXTENSIONS = %w[ .md .markdown .txt .vtt .srt .csv .json ].freeze

  # The originals whose stored file was skipped because it is a symlink, or lies outside the storage root.
  attr_reader :skipped

  # Every record's document, or those of these codes alone.
  def initialize(codes: nil)
    @codes = codes
    @skipped = []
  end

  def documents
    @documents ||= originals + decisions + wins
  end

  # What the owner sees before a rebuild: it changes whenever any document would.
  def digest
    Digest::SHA256.hexdigest(documents.map(&:signature).sort.join("\n"))
  end

  private
    def asked(records) = @codes ? records.where(code: @codes) : records.all

    def originals
      asked(Original).where.not(status: "descartado").includes(:file_blob, artifact: :people).order(:id).filter_map do |original|
        artifact = original.artifact
        content = [ artifact&.title, artifact&.summary, original.extracted_text.presence || stored_text(original) ].compact_blank.join("\n\n")

        if content.present?
          Document.new(id: original.code, bank: original.memory_bank, title: artifact&.title || original.file.filename.to_s,
            content:, tags: [ "classe:#{original.kind}", "prov:#{artifact&.prov || "doc"}", *people_tags(artifact&.people),
              *plan_tags(artifact&.project_codes) ])
        end
      end
    end

    def decisions
      asked(Decision).includes(:decided_by, :project, :superseded_by).order(:id).map do |decision|
        Document.new(id: decision.code, bank: "memory", title: decision.title,
          content: [ decision.title, decision.context, decision.rationale, decided_by(decision), superseded(decision) ].compact_blank.join("\n\n"),
          tags: [ "tipo:decisao", *prov_tag(decision.prov), *people_tags(decision.decided_by), *plan_tags([ decision.project&.code ]) ])
      end
    end

    def wins
      asked(Win).includes(:ref).order(:id).map do |win|
        Document.new(id: win.code, bank: "memory", title: win.title,
          content: [ win.title, win.result, win.evidence, win.impact ].compact_blank.join("\n\n"),
          tags: [ "tipo:entrega", *prov_tag(win.prov), *plan_tags([ project_code_of(win.ref) ]) ])
      end
    end

    def stored_text(original)
      blob = original.file.blob

      # Originals live on the Disk service (ADR-0006); a file kept anywhere else is not read.
      if blob&.service.respond_to?(:path_for) && TEXT_EXTENSIONS.include?(File.extname(blob.filename.to_s).downcase)
        read_stored(blob.service, blob.service.path_for(blob.key), original)
      end
    end

    # Opens the stored file without following a symlink (O_NOFOLLOW), and only when its folder resolves inside the
    # service's root.
    def read_stored(service, path, original)
      if File.realpath(File.dirname(path)).start_with?("#{File.realpath(service.root)}/")
        File.open(path, File::RDONLY | File::NOFOLLOW) { it.read }.force_encoding(Encoding::UTF_8).scrub
      else
        skip original
      end
    rescue Errno::ELOOP, Errno::EMLINK
      skip original
    rescue Errno::ENOENT, Errno::ENOTDIR, Errno::EISDIR
      nil
    end

    def skip(original)
      @skipped << original.code
      nil
    end

    def decided_by(decision)
      if decision.decided_by.any?
        I18n.t("memory.documents.decided_by", names: decision.decided_by.map(&:name).to_sentence(locale: :"pt-BR"))
      end
    end

    def superseded(decision)
      I18n.t("decisions.superseded_by", code: decision.superseded_by.code) if decision.superseded_by
    end

    def prov_tag(prov)
      prov.present? ? [ "prov:#{prov}" ] : []
    end

    def people_tags(people)
      Array(people).map { "pessoa:#{it.slug}" }
    end

    # A project's tag, and its goal's.
    def plan_tags(project_codes)
      Array(project_codes).compact.flat_map { |code| [ "proj:#{code}", *(goal_of_project[code]&.then { "goal:#{it}" }) ] }
    end

    def goal_of_project
      @goal_of_project ||= Project.joins(:goal).pluck("projects.code", "goals.code").to_h
    end

    def project_code_of(ref)
      case ref
      when Project then ref.code
      when Task, Deliverable then ref.project&.code
      end
    end
end
