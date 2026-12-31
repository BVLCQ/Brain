# The reader (E-17; the owner's pick C of `leitor`): one document, its original and the agent's summary under the
# Original and Resumo tabs, beside what came out of it (the decisions, tasks and questions that name it as their
# source, so the owner can check one against the other) and what it is linked to (people, projects).
#
# The Original tab shows the text extracted from the file, or the file's own text when it is plain text; anything else
# (a PDF with no text yet, audio, an image, a web page) is never rendered, only shown in its folder or downloaded. Both
# texts are untrusted: the summary goes through AgentText, and the original's text loses the terminal escapes and
# controls AgentText strips, and is printed escaped, as text.
class Original::Reading
  TABS = %w[ original resumo ].freeze

  # Plain text, by its type or its name, read up to a megabyte (Brain 2's reader cap, /api/file).
  TEXT_TYPES = %w[ text/plain text/markdown text/x-markdown text/csv text/tab-separated-values text/vtt ].freeze
  TEXT_EXTENSIONS = %w[ .md .markdown .txt .csv .tsv .vtt .srt .log ].freeze
  TEXT_BYTES = 1.megabyte

  Fact = Data.define(:code, :title, :prov)
  PersonLink = Data.define(:slug, :name)
  ProjectLink = Data.define(:code, :title)
  Place = Data.define(:filter, :value, :name)

  attr_reader :original

  def initialize(code, tab: nil)
    @original = Original.includes(file_attachment: :blob, artifact: :people).find_by!(code: Codes.parse(code))
    @tab = tab
  end

  def code
    original.code
  end

  # Whose send the capture was (his word, in person or relayed, or the sender's own): the origin's words on the reader's
  # line are true for an agent's note and an agent's capture alike. A capture the history does not name reads by its
  # origin: a snapshot is the agent's work, the rest came on his word (an import included).
  def sent_by_owner?
    event = original.events.where(action: "original_captured").order(:id).last
    event ? event.by_owner? : original.origin != "instantaneo"
  end

  def artifact
    original.artifact
  end

  def in_folder
    @in_folder ||= Original::InFolder.new(original)
  end

  # The tab asked for, or the one worth reading first: an original in the inbox has no summary yet.
  def tab
    @tab.presence_in(TABS) || (original.inbox? ? "original" : "resumo")
  end

  def title
    artifact&.title || filename
  end

  def filename
    original.file.filename.to_s
  end

  def date
    artifact&.occurred_on || original.captured_at.in_time_zone(Current.zone).to_date
  end

  # The agent's summary, read as agent text, or nil before the agent writes one.
  def summary
    AgentText.new(artifact.summary) if artifact&.summary.present?
  end

  # The original's text: what was extracted from it, or the file itself when it is plain text and still in its folder.
  def text
    @text = (original.extracted_text.presence || file_text)&.then { clean(it) } unless defined?(@text)
    @text
  end

  # Why there is no text to read: the file left its folder, it is one that runs (so only Baixar gives it), audio or video
  # waits for the agent's transcription (N-11), the file is too large for the reader, or it is not plain text.
  def no_text_reason
    if in_folder.missing?
      :missing
    elsif in_folder.executable?
      :executable
    elsif original.kind == "videos"
      :transcription
    elsif plain_text? && original.file.blob.byte_size > TEXT_BYTES
      :too_large
    elsif pdf_unreadable
      pdf_unreadable.in?(Original::Text::KEPT) ? Original::Text::PDF_REASONS.fetch(pdf_unreadable, :pdf_unreadable) : nil
    else
      :not_text
    end
  end

  # Why Brain could not read this PDF when it tried, or nil: the page reads none itself.
  def pdf_unreadable
    @pdf_unreadable ||= Original::Text.new(original).then { it.pdf_unreadable if it.note.nil? || it.missing_reason.to_s.start_with?("pdf_") }
  end

  # What came out of this original, by kind, in code order: decisions, tasks, questions.
  def facts
    @facts ||= {
      decisions: Decision.where(source: code).order(:code).map { Fact.new(code: it.code, title: it.title, prov: it.prov) },
      tasks: Task.where(source: code).order(:code).map { Fact.new(code: it.code, title: it.title, prov: it.prov) },
      questions: Question.where(source: code).order(:code).map { Fact.new(code: it.code, title: it.text, prov: it.prov) }
    }.reject { _2.empty? }
  end

  def people
    artifact ? artifact.people.sort_by(&:name).map { PersonLink.new(slug: it.slug, name: it.name) } : []
  end

  def projects
    codes = Array(artifact&.project_codes).uniq
    titles = Project.where(code: codes).pluck(:code, :title).to_h
    codes.map { ProjectLink.new(code: it, title: titles[it]) }
  end

  # Where it appears on "Todos os originais" (P-26): its month, its kind, each project and each person, or none of them.
  def places
    finder, none = Original::Finder.new, Original::Finder::NONE
    of_none = ->(filter) { [ [ filter, none, finder.name_of(filter, none) ] ] }

    [ [ :period, date.strftime("%Y-%m") ], [ :kind, original.kind ] ].map { |filter, value| [ filter, value, finder.name_of(filter, value) ] }
      .concat(projects.map { [ :project, it.code, it.title || it.code ] }.presence || of_none.(:project))
      .concat(people.map { [ :person, it.slug, it.name ] }.presence || of_none.(:person)).map { |filter, value, name| Place.new(filter:, value:, name:) }
  end

  # The one file's folder on this computer, by year, month and kind (P-05), and its name there; nil for one not yet in a folder.
  def shelf
    *folders, name = original.file.key.split("/")
    { folder: folders.join(" › "), name: } if Original::IN_FOLDER.match?(original.file.key)
  end

  private
    def file_text
      if plain_text? && original.file.blob.byte_size <= TEXT_BYTES && !in_folder.missing?
        File.open(in_folder.path, "rb") { it.read(TEXT_BYTES) }.to_s.force_encoding(Encoding::UTF_8).scrub("\u{FFFD}")
      end
    end

    def plain_text?
      TEXT_TYPES.include?(original.file.blob.content_type.to_s) || TEXT_EXTENSIONS.include?(File.extname(filename).downcase)
    end

    def clean(text)
      text.gsub(AgentText::ESCAPES, "").gsub(AgentText::LINE_BREAKS, "\n").gsub("\u2029", "\n\n").gsub(AgentText::CONTROLS, "")
    end
end
