# Each goal's progress and health as Brain 2's own program works them out (Q-111 A, spec/09 §3), for the report to put beside Brain's.
# The program runs on a temporary copy (Copy) and never on his folder: isolated (`-I -B`), in the copy, with an environment that has
# nothing of Brain's, bounded in time and in what it may answer. What came is here by then, so nothing in this stops an import: with no
# numbers there is a reason, which the report words (`configurations.imports.report_body.uncompared`). What keeps the program in the copy is
# the system's lock (Cage) and the script's own guard; and his folder is looked at again after it ran, so the report says what became of it.
class Brain2::Import::Comparison
  WHYS = %w[ no_python no_lock no_program changed disk failed slow unreadable ].freeze

  class Unanswered < StandardError
    attr_reader :why

    def initialize(why)
      @why = why.to_s
      super(@why)
    end
  end

  # Brain 2 runs on 3.11 to 3.14. Each by its version's own name and fixed place: macOS's `python3` may be a stand-in that opens a window.
  VERSIONS = %w[ 3.14 3.13 3.12 3.11 ].freeze
  PYTHONS = VERSIONS.flat_map do |version|
    [ *%w[ /opt/homebrew/bin /usr/local/bin /home/linuxbrew/.linuxbrew/bin /usr/bin ~/.local/bin ].map { "#{it}/python#{version}" },
      "/Library/Frameworks/Python.framework/Versions/#{version}/bin/python3", "~/.local/share/mise/installs/python/#{version}/bin/python3" ]
  end.freeze
  LIMIT = 1.megabyte

  class_attribute :pythons, default: PYTHONS
  # In seconds. The script ends itself a while later, for when nobody waits for it any more.
  class_attribute :timeout, default: 120
  class_attribute :machine, default: Memory::Runtime::Machine.new

  # `day` is the one Brain counted its own numbers on.
  def initialize(copy, folder:, fingerprint:, day:)
    @copy, @folder, @fingerprint, @day = copy, folder, fingerprint, day
  end

  # `{ "goals" => […] }`, or `{ "why" => … }`, and once the program ran whether his folder is another (`altered`). The block takes it while the copy is still held, and answers whether the copy stays.
  def call
    python = pythons.map { File.expand_path(it) }.find { machine.executable?(it) }
    return yield("why" => "no_python") unless python

    @copy.hold do |lock|
      stays = yield(@told = told { goals(python, lock) })
      @copy.delete unless stays && @ran
    end
  # The disk had no room for the copy's own folder.
  rescue SystemCallError
    @told ? raise : yield("why" => "disk")
  end

  private
    def told
      numbers = numbers_or_why { yield }
      @ran ? numbers.merge("altered" => @altered) : numbers
    end

    def numbers_or_why
      { "goals" => yield }
    rescue Unanswered => unanswered
      { "why" => unanswered.why }
    rescue Brain::DiskRefusal
      { "why" => "disk" }
    # His folder does not read any more, or a part of it is another thing.
    rescue Brain::Extensions::Refused, SystemCallError
      { "why" => "changed" }
    rescue StandardError => error
      # By its kind and where alone, as an import that stops.
      Rails.logger.warn("import comparison: #{error.class} #{Rails.backtrace_cleaner.clean(Array(error.backtrace)).first}")
      { "why" => "failed" }
    end

    def goals(python, lock)
      raise Unanswered, :failed unless importer

      goals = asking { it.goals(@folder, copy: @copy.path, fingerprint: @fingerprint) { |script| answer(python, script, lock) } }
      raise Unanswered, goals if goals.is_a?(Symbol)
      raise Unanswered, :unreadable unless goals.all? { it["health"].in?(Health::LEVELS) }

      goals
    end

    def answer(python, script, lock)
      cage = Brain2::Import::Cage.around(python, @copy.path) or raise Unanswered, :no_lock
      before = state or raise Unanswered, :changed

      @ran = true
      result = machine.run([ *cage, python, "-I", "-B", script ], env: environment, timeout:, chdir: @copy.path, limit: LIMIT, lock:)
      # The script found nothing holding it, so it loaded nothing of Brain 2.
      @ran = false if result.code.in?(Brain2::Import::Cage::REFUSED)
      raise Unanswered, :no_lock unless @ran
      raise Unanswered, result.timed_out? ? :slow : :failed unless result.ok?

      result.out
    ensure
      @altered = state != before if @ran
    end

    # What tells his folder as it is now from any other state of it, or nil when it does not read.
    def state
      asking { it.state(@folder) } if importer
    rescue Brain::Extensions::Refused, SystemCallError
      nil
    end

    def importer = @importer ||= Brain2::Import.importer
    def asking = Brain::Extensions.asking(@importer_name ||= Brain2::Import.importer_name) { yield importer }

    # Its home and its temporary folder are the copy. Noon, by the clock of its own zone, is the same day on both sides.
    def environment
      { "PATH" => "/usr/bin:/bin", "LANG" => "C.UTF-8", "HOME" => @copy.path.to_s, "TMPDIR" => @copy.path.to_s, "BRAIN_NOW" => "#{@day}T12:00:00" }
    end
end
