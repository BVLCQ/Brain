require "test_helper"

# A move cut by a real SIGKILL (P3-12c), in a child process with a database, an originals' folder and a file of its own:
# the owner confirms it on the page, and the process dies at each step of what follows. Wherever that is, his file is
# whole somewhere he is told of.
class Original::MoveCrashTest < ActiveSupport::TestCase
  include DropFixtures, ChildBrain

  TEXT = "# A nota que não pode se perder"

  # The owner's own two posts, the dialog and Aceitar, with the kill just before the named call.
  MOVE = <<~'RUBY'
    ActiveStorage::Blob.service.root = ENV.fetch("CRASH_FILES")
    file, step = ENV.fetch("CRASH_FILE"), ENV.fetch("CRASH_STEP")

    dying = Module.new do
      define_method(step.split(".").last) do |*args, **options, &block|
        Process.kill(:KILL, Process.pid) && sleep if step == "Approval.grant" || args.first.to_s.start_with?(File.dirname(file))
        super(*args, **options, &block)
      end
    end
    step.split(".").first.constantize.singleton_class.prepend(dying)

    page = ActionDispatch::Integration::Session.new(Rails.application)
    page.host! "127.0.0.1"
    page.get "/dev/session"
    page.post "/documentos/movimentos", params: { document: { paths: [ file ] } }, headers: { "Accept" => "text/vnd.turbo-stream.html, text/html" }
    ticket = page.response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1] or abort "no dialog: #{page.response.status}"
    page.post "/documentos/movimentos", params: { document: { paths: [ file ] }, gate: { ticket: } }
    abort "still alive: #{page.response.status}"
  RUBY

  # Saúde in the Brain that starts again: what it says, and its fix.
  RECOVER = <<~'RUBY'
    ActiveStorage::Blob.service.root = ENV.fetch("CRASH_FILES")
    before = Health::Checks.moves
    Current.set(presence: "owner") { Health::Fix[:moves].run(Health::Checks.machine) }
    puts "RESULT#{JSON.generate({ level: before.level, cause: before.cause, after: Health::Checks.moves.level })}"
  RUBY

  # Two presses of one Desfazer in two processes: the second comes while the first has its draft ready, and would die on
  # the second megabyte of a draft of its own.
  SECOND_UNDO = <<~'RUBY'
    ActiveStorage::Blob.service.root = ENV.fetch("CRASH_FILES")
    file = ENV.fetch("CRASH_FILE")
    owner = ->(&act) { Current.set(presence: "owner", &act) }
    id = owner.() { Original.drop(paths: [ file ], move: true).captured.sole.original.events.sole.id }

    dying = Module.new do
      def <<(chunk)
        @chunks = @chunks.to_i + 1
        Process.kill(:KILL, Process.pid) && sleep if @chunks == 2 && path.include?("voltando")
        super
      end
    end
    second = Module.new do
      define_method(:place) do
        unless $second
          $second = fork do
            File.prepend(dying)
            owner.() { Event.undo_together([ Event.find(id) ]) }
          rescue Brain::Error::Validation => refusal
            File.write(ENV.fetch("CRASH_FILES") + "/second", refusal.message)
          ensure
            Process.exit!(0)
          end
          Process.wait($second)
        end
        super()
      end
    end
    Original::Return.prepend(second)

    undone = owner.() { Event.undo_together([ Event.find(id) ]) }
    puts "RESULT#{JSON.generate({ particulars: undone.sole.particulars, not_returned: Original.not_returned(undone), moves: Health::Checks.moves.level })}"
  RUBY

  # The same presses at once in two threads, as Puma has them, on a whole folder, some rounds in a row.
  AT_ONCE = <<~'RUBY'
    ActiveStorage::Blob.service.root = ENV.fetch("CRASH_FILES")
    folder, day = File.dirname(ENV.fetch("CRASH_FILE")), Time.at(1_600_000_000)
    owner = ->(&act) { Current.set(presence: "owner", &act) }

    rounds = 6.times.map do |round|
      texts = 30.times.to_h { |n| [ "#{folder}/#{n}.txt", "r#{round} n#{n} " * 20_000 ] }
      texts.each { |path, text| File.write(path, text) && File.utime(day, day, path) }
      ids = owner.() { Original.drop(paths: texts.keys, move: true).captured.map { it.original.events.sole.id } }

      said = 2.times.map { |k| Thread.new { sleep 0.03 * k * round; owner.() { Original.not_returned(Event.undo_together(Event.find(ids))) } rescue $!.class.name } }.map(&:value)
      found = texts.count { |path, text| File.exist?(path) && File.read(path) == text && File.mtime(path) == day }
      extra = Dir.children(folder).size - texts.size
      texts.each_key { FileUtils.rm_f(it) }
      { said:, found:, extra: }
    end
    puts "RESULT#{JSON.generate(rounds)}"
  RUBY

  # The owner's Aceitar, and Desfazer pressed again and again from the instant the move's event can be seen (PR #53's fourth
  # review): the first undo used to find the file still in its place, say it was back, and see it deleted. Real requests,
  # and a file big enough for the gap between the commit and the leaving to be wide, with no hook in the code. The undo is of
  # the last one alone, which is in its place all the while the big one is read.
  UNDONE_AT_ONCE = <<~'RUBY'
    ActiveStorage::Blob.service.root = ENV.fetch("CRASH_FILES")
    folder = File.dirname(ENV.fetch("CRASH_FILE"))
    warm = Current.set(presence: "owner") { Original.capture(io: StringIO.new("aquece"), filename: "aquece.md") }.events.sole.id
    page = -> { ActionDispatch::Integration::Session.new(Rails.application).tap { it.host!("127.0.0.1") && it.get("/dev/session") } }

    texts = { "um.bin" => Random.new(1).bytes(150_000_000), "dois.bin" => "pequeno", "tres.bin" => "outro" }.transform_keys { "#{folder}/#{it}" }
    texts.each { |path, text| File.binwrite(path, text) }

    mover = page.()
    mover.post "/documentos/movimentos", params: { document: { paths: texts.keys } }, headers: { "Accept" => "text/vnd.turbo-stream.html, text/html" }
    ticket = mover.response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1] or abort "no dialog: #{mover.response.status}"

    # One undo before, so the first that counts is not the slow first request of a process.
    browser = page.()
    browser.post "/eventos/#{warm}/desfazer"
    browser.follow_redirect!

    undoer = Thread.new do
      said, slowest = [], 0
      ids = []
      sleep 0.001 until (ids = ApplicationRecord.connection_pool.with_connection { Event.where(action: "original_captured").where("json_extract(particulars, '$.moved_from') IS NOT NULL").order(:id).ids }).any?
      until said.last.to_s.start_with?("Desfeito") || said.size > 2_000
        began = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        browser.post "/eventos/#{ids.last}/desfazer"
        said << (browser.flash[:notice] || browser.flash[:alert])
        slowest = [ slowest, Process.clock_gettime(Process::CLOCK_MONOTONIC) - began ].max unless said.last.to_s.start_with?("Desfeito")
        sleep 0.005
      end
      browser.post "/eventos/#{ids.second}/desfazer", params: { together: [ ids.first ] }
      [ said, slowest ]
    end
    mover.post "/documentos/movimentos", params: { document: { paths: texts.keys }, gate: { ticket: } }
    said, slowest = undoer.value

    ids = Event.where(action: "original_captured").where("json_extract(particulars, '$.moved_from') IS NOT NULL").order(:id).ids
    whole = texts.count { |path, text| File.exist?(path) && File.binread(path) == text }
    puts "RESULT#{JSON.generate({ moved: mover.flash[:notice], first: said.first, last: said.last, code: Event.find(ids.last).code, refusals: said.uniq.size - 1, slowest:, whole:, files: Dir.children(folder).size, moves: Health::Checks.moves.level })}"
  RUBY

  # A move while another connection reads an older moment of the database, and the same with nobody reading.
  READER = <<~'RUBY'
    ActiveStorage::Blob.service.root = ENV.fetch("CRASH_FILES")
    file, other = ENV.fetch("CRASH_FILE"), "#{ENV.fetch("CRASH_FILE")}.outro"
    File.write(other, "outra nota")
    owner = ->(&act) { Current.set(presence: "owner", &act) }
    ApplicationRecord.connection.raw_connection.busy_handler_timeout = 200

    reader = SQLite3::Database.new(ApplicationRecord.connection_db_config.database)
    reader.execute("BEGIN")
    reader.execute("SELECT count(*) FROM events")
    busy = owner.() { Original.drop(paths: [ file ], move: true) }
    stayed = File.exist?(file)
    reader.execute("COMMIT")
    free = owner.() { Original.drop(paths: [ other ], move: true) }

    puts "RESULT#{JSON.generate({ busy: busy.left_behind, stayed:, free: free.left_behind, gone: !File.exist?(other), flush: ApplicationRecord.connection.select_value("PRAGMA checkpoint_fullfsync") })}"
  RUBY

  setup do
    @file = drop_file(drop_folder.join("nota.md"), TEXT)
    @brain, @database = child_brain, child_brain.join("brain.sqlite3")
  end

  test "before the commit, leaves the file in its place and records nothing" do
    die_at "Approval.grant"

    assert_equal TEXT, @file.read
    assert_equal [ 0, 0 ], recorded
  end

  test "after the commit, leaves the file in its place with its copy and its row in Brain" do
    die_at "File.rename"

    assert_equal TEXT, @file.read
    assert_equal [ 1, 1 ], recorded
    assert_equal [ TEXT ], stored
  end

  # A power loss takes what was not flushed, which is SQLite's log: without it, the row must be in the database's own file.
  test "before a file leaves, has its row in the database's own file, whatever becomes of the log" do
    die_at "File.rename"
    log = @brain.children.select { it.basename.to_s.start_with?("#{@database.basename}-") }

    assert_not_empty log, "the process died with its log on the disk"
    log.each(&:delete)

    assert_equal [ 1, 1 ], recorded
  end

  test "keeps the file while a reader keeps the commit from being flushed, and takes one when nobody does" do
    assert_equal({ "busy" => [ @file.to_s ], "stayed" => true, "free" => [], "gone" => true, "flush" => 1 }, result_of(READER))
  end

  test "between the rename and the delete, leaves the file whole under a name Saúde tells the owner and gives back" do
    die_at "File.delete"

    aside = @file.dirname.children.sole
    assert_match(/\Asaindo-para-o-brain-\h{16}\z/, aside.basename.to_s)
    assert_equal [ TEXT, [ 1, 1 ], [ TEXT ] ], [ aside.read, recorded, stored ]

    out, = child(RECOVER)
    found = JSON.parse(out[/RESULT(.*)/, 1] || flunk(out))

    assert_equal %w[ aviso ok ], found.values_at("level", "after")
    assert_match "nota.md (agora #{aside.basename}; a cópia é SRC-", found["cause"]
    assert_equal [ [ @file ], TEXT ], [ @file.dirname.children, @file.read ]
  end

  test "gives the file back whole when a second undo comes in the middle, in another process that dies" do
    text = "0123456789abcdef" * 200_000
    @file.write(text)

    found = result_of(SECOND_UNDO)

    assert_equal text.size, @file.size
    assert_equal text, @file.read
    assert_equal [ { "reason" => found["particulars"]["reason"], "moved_back" => @file.to_s }, [], "ok" ], found.values_at("particulars", "not_returned", "moves")
    assert_match "já está sendo devolvido ao lugar", @brain.join("files/second").read
    assert_equal [ @file ], @file.dirname.children
  end

  test "gives every file of a folder back once, whole and with its day, when two undos of it run at once" do
    @file.delete

    result_of(AT_ONCE).each do |round|
      assert_equal [ 30, 0 ], round.values_at("found", "extra"), round.inspect
      assert_equal 1, round["said"].count([]), "one undo gives them all back, and the other is refused: #{round["said"]}"
      assert_includes [ "Brain::Error::Validation", "Event::Undoable::Refused" ], (round["said"] - [ [] ]).sole
    end
  end

  test "never says that a file still leaving is back: the undo is refused at once, and gives them all back once they left" do
    @file.delete

    found = result_of(UNDONE_AT_ONCE)

    assert_equal "O arquivo ainda está saindo do lugar. Nada mudou: espere um instante e desfaça de novo.", found["first"]
    assert_match(/\ADesfeito: .*#{found["code"]}/, found["last"])
    assert_equal [ "3 originais movidos para o Brain.", 1, 3, 3, "ok" ], found.values_at("moved", "refusals", "whole", "files", "moves"), found.inspect
    assert_operator found["slowest"], :<, 2, "refused, not kept waiting"
  end

  private
    def result_of(script)
      out, = child(script)
      JSON.parse(out[/RESULT(.*)/, 1] || flunk(out.last(3_000)))
    end

    def die_at(step)
      out, status = child(MOVE, "CRASH_STEP" => step)

      assert_equal Signal.list["KILL"], status.termsig, "the child was to die at #{step}: #{out.last(2_000)}"
    end

    def child(script, env = {})
      run_child(script, { "CRASH_FILES" => @brain.join("files").to_s, "CRASH_FILE" => @file.to_s }.merge(env))
    end

    # The rows and the events of the move that the dead process committed, as another connection reads them.
    def recorded
      database = SQLite3::Database.new(@database.to_s)
      [ "SELECT count(*) FROM originals WHERE origin = 'movido'",
        "SELECT count(*) FROM events WHERE json_extract(particulars, '$.moved_from') IS NOT NULL" ].map { database.get_first_value(it) }
    ensure
      database&.close
    end

    def stored
      @brain.glob("files/2*/**/*").select(&:file?).map(&:read)
    end
end
