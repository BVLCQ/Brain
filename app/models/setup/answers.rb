# Sobre você, answered (B-13, C-10): three short questions, documents of his, or both. The answers become one original and
# each document another, with this step as their source; nothing here changes his profile, which an agent proposes from them
# (Setup::Draft) and he applies. A document Brain already had stays one original (E-16), and counts as given here like any
# other (Setup::Given).
class Setup::Answers
  QUESTIONS = %i[ work people now ].freeze
  LIMIT = 3_000
  FILES_MAX = 5
  # Past this, Brain reads no text from a file.
  FILE_BYTES = Original::Text::FILE_BYTES

  # What he gave the step and did not discard since, the oldest first.
  def self.originals = Setup::Given.originals(step)

  def self.step = Setup::CORE.find { it.key == "sobre" }

  # `sent` is what the save took in, the originals Brain already had included, and `closed` the tasks it closed.
  attr_reader(*QUESTIONS, :files, :errors, :sent, :closed)

  def initialize(work: nil, people: nil, now: nil, files: [])
    @work, @people, @now = [ work, people, now ].map { it.to_s.gsub("\r\n", "\n").gsub(/\A[[:space:]]+|[[:space:]]+\z/, "") }
    @files = Array(files)
    @errors, @sent, @closed = {}, [], []
  end

  # Whether it was kept. With nothing written, what the step already has is enough.
  def save
    @errors = refusals

    if errors.empty?
      keep
      @closed = Setup::Skip.new(self.class.step).settle(documents: self.class.originals.pluck(:code))
    end
    errors.empty?
  end

  # Whether anything of it was new to Brain.
  def captured?
    sent.any?(&:previously_new_record?)
  end

  private
    def refusals
      errors = QUESTIONS.select { public_send(it).length > LIMIT }.index_with { say(:too_long, max: LIMIT) }
      errors[:files] = file_refusal if file_refusal
      errors[:nothing] = say(:nothing) if words.empty? && files.empty? && !Setup.new.settled?(self.class.step)
      errors[:files] ||= say(:files_again) if errors.any? && files.any?
      errors
    end

    def file_refusal
      if files.size > FILES_MAX
        say(:too_many_files, max: FILES_MAX)
      elsif (empty = files.find { it.size.zero? })
        say(:empty_file, name: empty.original_filename)
      elsif (large = files.find { it.size > FILE_BYTES })
        say(:large_file, name: large.original_filename, max: FILE_BYTES / 1.megabyte)
      end
    end

    # The same bytes sent twice find what the first sending kept, so one that stopped halfway is sent again whole.
    def keep
      @sent = files.map { kept Original.capture(io: it.to_io, filename: it.original_filename, source:) }
      @sent << kept(Original.note(text:, source:)) if words.any?
      Setup::Given.record(self.class.step, sent)
    end

    # One he had discarded, and hands in again, comes back.
    def kept(original)
      original.tap { it.return_to_inbox(source:) if it.discarded? }
    end

    def words
      QUESTIONS.index_with { public_send(it) }.compact_blank
    end

    def text
      parts = words.map { |question, answer| "## #{I18n.t(question, scope: "setup.answers.questions")}\n\n#{answer}" }
      [ "# #{I18n.t("setup.answers.heading")}", *parts ].join("\n\n")
    end

    def source = self.class.step.source

    def say(key, **)
      I18n.t(key, scope: "setup.answers.missing", **)
    end
end
