# Saúde's checks (B-07, spec/08 §6), the port of Brain 2's `doctor`: one finding per check, with its level (ok, aviso
# or erro), its cause in plain words, never a path or a command (L-07), when it ran, and what fixes it: a fix of its own
# (Health::Fix), or the screen where the owner fixes it. Configurações › Saúde shows them (the owner's pick D of
# `cfg-saude`), and `brain health --json` and `brain_health` read them (Health::Report).
#
# What they read of the machine goes through `machine` (Health::Machine), which tests replace with a fake.
module Health::Checks
  # `reason` names the cause's key, which the support bundle carries instead of the cause: a cause may name a file.
  # `label` names an extension's check, from its own locale; the Core's are named in Saúde's own. `fix` is the check
  # whose Health::Fix the card offers, and `link` the Configurações section that fixes it (spec/08 §6: "Abrir Fontes").
  Finding = Data.define(:check, :level, :cause, :reason, :label, :checked_at, :fix, :link) do
    def initialize(check:, level:, cause:, reason: level, label: nil, checked_at: Time.current, fix: nil, link: nil)
      super(check: check.to_s, level: level.to_s, cause:, reason: reason.to_s, label:, checked_at:, fix:, link:)
    end

    def title
      label || I18n.t(check, scope: "health.labels")
    end

    def problem?
      level != "ok"
    end

    # The fix, while the check asks for one.
    def repair
      Health::Fix[fix] if problem? && fix
    end
  end

  # Worst first.
  LEVELS = Brain::Extensions::HealthFinding::LEVELS.reverse.freeze

  # Free space on the data folder's disk below which a check warns, and below which it is an error.
  LOW_DISK = 2.gigabytes
  FULL_DISK = 500.megabytes

  # How many files with no original a cause names.
  STRAYS_NAMED = 5
  # How long a restore that did not hold is told.
  RESTORE_TOLD_FOR = 7.days

  # The production SQLite files by the names Rails gives their databases.
  DATABASE_NAMES = { "production" => "primary", "production_cache" => "cache", "production_queue" => "queue", "production_cable" => "cable" }.freeze

  mattr_accessor :machine, default: Health::Machine.new

  extend self

  # The Core's checks, then those of the extensions that are on (spec/11 §3, P2-12).
  EVERY = %i[ instance database search storage disk originals moves agents sources auto_sync clock service update backup restore kept memory phone natives packages catalog extensions ].freeze

  def all
    EVERY.flat_map { |check| guarded(check) { Array(send(check)) } }
  end

  # The data folder: there, and the owner's alone (0700, spec/08 §2 step 4). A checkout has none of its own.
  def instance
    if !machine.data_folder?
      finding :instance, "ok", :checkout, version: Brain::Constants::VERSION
    elsif !machine.data_dir_writable?
      finding :instance, "erro", :unwritable, fix: "instance"
    elsif machine.data_dir_mode != 0o700
      finding :instance, "aviso", :open, fix: "instance"
    else
      finding :instance, "ok", :ok, version: Brain::Constants::VERSION
    end
  end

  # SQLite's quick check of each database. The search's table has a row of its own.
  def database
    databases = machine.databases.keys
    broken = databases.reject { machine.quick_check(it) == "ok" }

    if broken.any?
      finding :database, "erro", :broken, count: broken.size, databases: broken.map { database_name(it) }.to_sentence, fix: "database"
    else
      finding :database, "ok", :ok, count: databases.size
    end
  end

  # Whether what is saved can be found (issue #112, Search::Standing): records the search misses, entries of records that are
  # gone, or a search that does not hold together or does not answer a real one. When it cannot count, it says that.
  def search
    standing = machine.search_standing

    if Search::Standing.damaged?(machine) then finding :search, "erro", :damaged, fix: "search"
    elsif standing.out.positive? then finding :search, "aviso", :out, count: standing.out, names: listed(standing.codes(STRAYS_NAMED), standing.out), fix: "search"
    elsif standing.leftovers.positive? then finding :search, "aviso", :leftovers, count: standing.leftovers, fix: "search"
    else finding :search, "ok", :ok
    end
  rescue ActiveRecord::StatementInvalid => error
    Rails.error.report(error, handled: true, context: { health_check: :search })
    finding :search, "erro", :uncounted, fix: "search"
  end

  # Issue #218: a database left both at the data folder's root and in storage/ (Brain::StorageLocation).
  def storage
    conflicts = machine.data_folder? ? machine.storage_location.conflicts : []

    if conflicts.any?
      finding :storage, "aviso", :both, count: conflicts.size, fix: "storage",
        databases: conflicts.map { database_name(DATABASE_NAMES.fetch(it, it)) }.to_sentence
    else
      finding :storage, "ok", :ok
    end
  end

  def disk
    free = machine.free_bytes

    if free.nil?
      finding :disk, "aviso", :unknown
    elsif free < FULL_DISK
      finding :disk, "erro", :full, free: size(free)
    elsif free < LOW_DISK
      finding :disk, "aviso", :low, free: size(free)
    else
      finding :disk, "ok", :ok, free: size(free)
    end
  end

  # P-05: the originals' folder is for looking, not for editing, so a file renamed or moved there by hand is a broken
  # original. Its fix finds the file by its bytes and puts it back. A file there that no original has is only named: a save
  # a kill cut leaves one (apps/brain #109), and so may the owner, and Brain deletes nothing of his.
  def originals
    missing = Original.with_missing_file

    if missing.any?
      finding :originals, "erro", :missing, count: missing.size, fix: "originals",
        originals: missing.map { "#{it.code} (#{it.file.filename})" }.to_sentence
    elsif (strays = Original.stray_files).any?
      finding :originals, "aviso", :strays, count: strays.size, files: named_strays(strays)
    else
      finding :originals, "ok"
    end
  end

  # A move, or its undo, cut halfway leaves a file of the owner's folder under a name of Brain's (P3-12c): his own file, on
  # its way out, or Brain's draft of one on its way back. Each is named with the name it has now, never with its folder.
  def moves
    drafts, files = Original::MoveLeftover.all.partition(&:draft?)
    by_hand, left = files.partition(&:by_hand?)
    said = { left:, by_hand:, drafts: }.reject { |_, leftovers| leftovers.empty? }

    if said.empty?
      finding :moves, "ok"
    else
      cause = said.map { |reason, leftovers| leftover_words(reason, leftovers) }.join(" ")
      Finding.new(check: :moves, level: "aviso", cause:, reason: said.keys.first, fix: ("moves" if left.any? || drafts.any?))
    end
  end

  # The agents connected on Configurações › Agentes (F-09), each read back from its home as Conectar left it: its token
  # and the token's file, Brain's server in its config, the CLI the server calls, and the skill (spec/07 §6,
  # Harness::Drifting). What drifted is worded per agent, never with a path, and Agentes is where it is fixed. Saúde runs
  # it on every run of its checks, and the daily job (Harness::DriftCheckJob) runs them once a day.
  def agents
    harnesses = Harness.connected.order(:name).to_a
    drifted = harnesses.map { [ it, drift_of(it) ] }.select { |_, parts| parts.any? }

    if harnesses.empty?
      finding :agents, "aviso", :none, link: "agents"
    elsif drifted.any?
      finding :agents, "aviso", :drift, count: drifted.size, link: "agents", agents: drifted.map { |harness, parts|
        I18n.t("health.checks.agents.agent", agent: harness.name, parts: parts.map { I18n.t(it, scope: "health.checks.agents.parts") }.to_sentence)
      }.join("; ")
    else
      finding :agents, "ok", :ok, count: harnesses.size, agents: harnesses.map(&:name).to_sentence
    end
  end

  # Sources that failed their last reads in a row, then those that wait for their tools, as Visão geral counts them. One
  # that is stopped warns of nothing, since he may have chosen it, and is never counted among those that are read.
  def sources
    sources = Source.where(enabled: true).order(:kind, :key)
    failing = sources.select(&:failing?)

    if failing.any?
      finding :sources, "aviso", :failing, count: failing.size, sources: failing.map { "#{it.kind} #{it.key}" }.to_sentence, link: "sources"
    elsif (toolless = sources.select(&:toolless?)).any?
      finding :sources, "aviso", :toolless, count: toolless.size, sources: toolless.map { "#{it.kind} #{it.key}" }.to_sentence, link: "sources"
    elsif (stopped = sources.select(&:stopped?)).any?
      read = sources.size - stopped.size
      finding :sources, "ok", :stopped, count: stopped.size, read: ("#{I18n.t("health.checks.sources.ok", count: read)} " if read.positive?)
    else
      finding :sources, "ok", :ok, count: sources.count
    end
  end

  # The Auto-sync round that read nothing (P4-11b, spec/07 §5): the last round's agent step failed on the pull
  # accounting, and the card names what it missed, with Sincronizar agora on it — never an agent probe, which passes
  # even with no connector — and Rotina one click away. Every other outcome of the last round needs nothing here:
  # its steps say so on Rotina, and a failed read in a row is the sources check above.
  def auto_sync
    round = AutoSync.last_round
    missed = round&.arguments&.dig("reading", "missed")

    if round&.steps&.find { it.key == "agent" }&.failed? && missed.present?
      finding :auto_sync, "aviso", :silent, sources: missed.to_sentence, link: "routine"
    else
      finding :auto_sync, "ok", :ok
    end
  end

  # The zone Brain reads its dates in (B-14): the system's own, never one it had to fall back on.
  def clock
    if machine.zone_source == :fallback
      finding :clock, "aviso", :fallback, zone: machine.zone_name
    else
      finding :clock, "ok", :ok, zone: machine.zone_name
    end
  end

  # The login service that opens Brain when the owner logs in (spec/08 §2 step 5), or does not, as he chose.
  def service
    case state = machine.service
    when :running then finding :service, "ok", machine.system_name == "wsl" ? :running_wsl : :running
    when :checkout, :off then finding :service, "ok", state
    when :disabled then finding :service, "aviso", state, fix: "service"
    when :missing then finding :service, "erro", state
    else finding :service, "aviso", state
    end
  end

  # The version (spec/08 §5, P8-05): a warning while a newer one waits or the last update had to be switched back, with
  # Atualização e Novidades one click away; an error when the old version did not start by itself after the way back, or
  # when a switch is left open with its updater gone (#270). It reads the files the checks and the updater keep, never
  # the network.
  def update
    job = Update.job.read
    state = Update.state

    if job && job["start_failed"] && !job["settled"]
      finding :update, "erro", :start_failed, link: "update", version: job.dig("plan", "version"), from: job.dig("plan", "from")
    elsif stuck?(job)
      finding :update, "erro", :stuck, link: "update", version: job.dig("plan", "version")
    elsif job && job["reason"] == "interrupted" && job["status"] == "rolled_back" && !job["settled"]
      finding :update, "erro", :interrupted, link: "update", from: job.dig("plan", "from")
    elsif job && job["status"] == "rolled_back" && !state.available.nil?
      finding :update, "aviso", :rolled_back, link: "update", version: job.dig("plan", "version"), from: job.dig("plan", "from")
    elsif job && job["status"] == "failed" && job["rollback"] == "incomplete"
      finding :update, "erro", :incomplete, link: "update"
    elsif (available = state.available)
      finding :update, "aviso", :available, link: "update", version: available["version"], installed: Update.installed_version
    else
      finding :update, "ok", :ok, version: Update.installed_version
    end
  end

  # The backup's age (C-11, spec/06 §6), as Configurações › Backup says it (Backup::Standing). It warns while the last one did
  # not end or misses originals, the weekly one is late, waits for his consent or was turned off by somebody else, its folder
  # takes no copy, or the disk kept one Brain deleted: all that hold are said, in one row, none hidden by another. Off by the
  # owner is his choice, and is said, not warned.
  def backup
    standing = Backup::Standing.new
    warnings = backup_warnings(standing).map { |reason, details| finding(:backup, "aviso", reason, link: "backup", **details) }
    return warnings.first.with(cause: warnings.map(&:cause).join(" ")) if warnings.any?

    last, at = standing.last, (backup_time(standing.last.moment) if standing.last)
    if last && !standing.weekly? then finding :backup, "ok", :off_with_copy, at:
    elsif last then finding :backup, "ok", last.cloud? ? :cloud : :ok, at:
    elsif standing.weekly? then finding :backup, "ok", :none, at: backup_time(standing.next_at)
    else finding :backup, "ok", :off
    end
  end

  # The last restore (P6-05b, spec/06 §6), in the file its program keeps: no row while there never was one. An error when a
  # switch is left open or could not be settled, or today's Brain did not start by itself after the way back; a warning, for
  # a week, when one went back or did not go on, and why. One that ended well says which Brain this is.
  def restore
    job = Backup::Restore.job
    return unless (state = job.read)

    at, why = state.dig("plan", "at"), state["said"] || I18n.t(state["reason"] || "unexpected", scope: "restores.reasons", default: :"restores.reasons.unexpected")
    lately = Time.iso8601(state["updated_at"].to_s).after?(RESTORE_TOLD_FOR.ago)

    if job.running? then finding :restore, "ok", :running
    elsif state["rollback"] == "incomplete" then finding :restore, "erro", :incomplete
    elsif state["start_failed"] && lately then finding :restore, "erro", :start_failed, why:, link: "backup"
    elsif state["status"] == "running" && state["journal"] then finding :restore, *(sound_restore?(state) ? [ "ok", :running ] : [ "erro", :stuck ]), at:, link: "backup"
    elsif state["status"] == "succeeded" then restored(state, at:)
    elsif state["status"] == "rolled_back" && lately then finding :restore, "aviso", :rolled_back, at:, why:, link: "backup"
    elsif state["status"].in?(%w[ failed running ]) && lately then finding :restore, "aviso", :failed, at:, why:, link: "backup"
    end
  rescue ArgumentError
    nil
  end

  # What a kept Brain he let go left on the disk (Backup::Restore::LettingGo), tried again every five minutes; nothing waits for it.
  def kept
    left = Backup::Restore::LettingGo.left or return

    if left.stranded.positive? then finding :kept, "aviso", :stranded, count: left.stranded
    else finding :kept, "aviso", :erasing, count: left.files, size: ActiveSupport::NumberHelper.number_to_human_size(left.bytes)
    end
  end

  # The memory runtime (B-04, spec/05 §1): what Brain's watch found the last time it looked (Services::Watch), read from
  # the runtime's state file, never the machine asked again. The fix starts the job that repairs what it found. With
  # memory off, a decider's server the owner no longer chose is still Brain's business: its fact lives under the
  # watch's own `decider` entry, and is shown as a warning with its repair.
  def memory
    watch = Memory::Runtime::State.new(Memory::Runtime.machine.data_dir).watch
    decider = watch["decider"].is_a?(Hash) ? watch["decider"] : {}

    if Memory.mode == "none" || Memory.provider.nil? || watch["off"]
      # The decider's entry is the off look's own word, fresh each time it looks; a top-level problem here is
      # one an older look left, and is not shown (memory is off).
      if decider["problem"].present?
        finding :memory, "aviso", :problem,
          problem: I18n.t(decider["problem"], scope: "memory.runtime.problems", default: ""), fix: "memory"
      else
        server = MemorySetup.current.leaving.server
        server ? finding(:memory, "ok", :off_with_server, server:) : finding(:memory, "ok", :off)
      end
    elsif Memory::Provider.broken?(Memory.provider)
      # Before the server's: it may be up, and nothing here can speak with it.
      finding :memory, "aviso", :broken, link: "extensions"
    elsif Memory.elsewhere? && (trouble = Memory::OtherServer::Standing.new.to_s)
      # Not Brain's to repair: no fix, and the way to look again or come back is on Memória (P5-14).
      finding :memory, "aviso", :other_down, trouble:, link: "memory"
    elsif Memory.elsewhere? && decider["problem"].present?
      finding :memory, "aviso", :problem, problem: I18n.t(decider["problem"], scope: "memory.runtime.problems", default: ""), fix: "memory"
    elsif (problem = watch["problem"]).present?
      # A repair is what already failed there: the way out is on Memória (#406). The watch names LM Studio off before the server.
      if problem == "embeddings_unsupported"
        finding :memory, "aviso", :unsupported, problem: I18n.t(problem, scope: "memory.runtime.problems"), link: "memory"
      elsif problem.in?(%w[ server_unhealthy server_stopped ]) && Memory::Renewal.seen_to_fail?
        finding :memory, "aviso", :too_old, link: "memory"
      else
        finding :memory, "aviso", :problem, problem: I18n.t(problem, scope: "memory.runtime.problems", default: ""), fix: "memory"
      end
    elsif watch["checked_at"].blank?
      finding :memory, "ok", :unchecked
    else
      finding :memory, "ok", :ok
    end
  end

  # Brain starts without the phone's port when nobody has one free for it (ADR-0035 item 2). A checkout has none to look at. A way that
  # Brain closed by itself, for a reason, is an error until he turns it on again, or its extension off (item 14).
  def phone
    return unless Brain::PhonePort.wanted?

    if (closed = Phone::Way.closed_for_a_reason)
      why = closed.particulars["why"]
      why = Gate::Line.theirs(why).to_s unless Extension.find_by(name: closed.particulars["extension"])&.kind == "official"
      finding(:phone, "erro", :closed, at: backup_time(closed.created_at), why:, link: "phones")
    elsif Brain::PhonePort.number
      finding(:phone, "ok", :ok)
    else
      finding(:phone, "aviso", Brain::PhonePort.first ? :none : :no_number)
    end
  end

  # Native local extensions (N-06, spec/11 §8): a warning that the guarantees are suspended while the code of one runs in
  # Brain, and an error for each one that failed to load or to come back after an update, with its reason, which the card
  # pairs with Tentar de novo and the request for the owner's agent (`native.<name>`). Nothing when there is neither.
  def natives
    running = Extension::Natives.running
    suspended = (finding(:natives, "aviso", :suspended, count: running.size, names: running.to_sentence) if running.any?)
    failed = Extension::Natives.failures.map do |row|
      Finding.new(check: "native.#{row.name}", level: "erro", reason: "native",
        label: I18n.t("health.labels.native", name: row.name), cause: I18n.t("health.checks.natives.failed", name: row.name, error: row.last_error))
    end
    [ suspended, *failed ].compact
  end

  # The declarative extensions' packages (N-03, spec/11 §7): an error for each one that is left out, with its reason, one
  # that he left on and whose package is gone among them (Extension::LeftOut). Its reason is `extension`, so the support
  # bundle never names it. And a warning for each that is on with something the lint guessed at (ADR-0030 item 26).
  def packages
    left_out = Extension::LeftOut.all(Extension.switched_on).values.map do |left|
      Finding.new(check: "#{left.name}.package", level: "erro", cause: left.message, reason: "extension", label: I18n.t("health.labels.package", name: left.title))
    end
    left_out + removed_packages + Brain::Extensions.registry.packages.slice(*Extension.on.pluck(:name)).values.select { it.doubts.any? }.map do |package|
      Finding.new(check: "#{package.name}.package", level: "aviso", cause: package.doubts.map(&:message).join(" "), reason: "extension", label: I18n.t("health.labels.package", name: package.manifest.title))
    end
  end

  # The catalog's list of removed extensions (R15, Extension::Catalog): no row while there is nothing to ask it. One that did
  # not answer, or answered what is no list, turned nothing off, and the row says which list goes on ruling; a catalog that is
  # only out of reach is a warning once that list is old.
  def catalog
    return unless Extension::Catalog.wanted?

    error, at = Extension::Catalog.error, Extension::Catalog.read_at
    return finding(:catalog, "ok", at ? :ok : :unread, at: (backup_time(at) if at)) if error.nil?

    standing = at ? I18n.t("health.checks.catalog.standing", at: backup_time(at)) : I18n.t("health.checks.catalog.never")
    quiet = error == "offline" && at&.after?(Extension::Catalog::OLD.ago)
    Finding.new(check: :catalog, level: quiet ? "ok" : "aviso", reason: error, cause: "#{I18n.t(error, scope: "health.checks.catalog")} #{standing}")
  end

  # Each extension's check answers a HealthFinding; one that fails is itself an error on Saúde, never a broken page.
  def extensions
    Brain::Extensions.slots(:health_check).map do |entry|
      check, label = "#{entry.extension}.#{entry.key}", I18n.t(entry.attributes[:label])

      begin
        answer = Brain::Extensions.asking(entry.extension) { entry.attributes[:with].constantize.call }
        Finding.new(check:, level: answer.level, cause: answer.cause, reason: "extension", label:)
      rescue StandardError => error
        Rails.error.report(error, handled: true, context: { extension: entry.extension, health_check: entry.key })
        Finding.new(check:, level: "erro", cause: I18n.t("health.checks.extension.failed", extension: entry.extension), reason: "extension", label:)
      end
    end
  end

  private
    # Those he has and the catalog removed, each with why (R15). They are off, by the list, whatever he had chosen; one that is on
    # all the same did not let itself be turned off, and that is an error.
    def removed_packages
      on = Extension.switched_on.pluck(:name)
      Extension::Catalog.removed_among(Extension.where(kind: "declarative").pluck(:name)).map do |name, why|
        Finding.new(check: "#{name}.catalog", level: on.include?(name) ? "erro" : "aviso", cause: Extension::Catalog.words(why, on: on.include?(name)), reason: "extension",
          label: I18n.t("health.labels.package", name: Brain::Extensions.registry.manifest(name)&.title || name))
      end
    end

    # What is broken is said in its own row, and leaves the other rows and the page as they are.
    def guarded(check)
      yield
    rescue StandardError => error
      Rails.error.report(error, handled: true, context: { health_check: check })
      Finding.new(check:, level: "erro", reason: "unread", cause: I18n.t("health.checks.unread"))
    end

    # One agent's files that fail to read in a way the drift check did not foresee are that agent's drift, reported,
    # never a broken Saúde, Visão geral or `brain_health`, as an extension's check that fails is.
    def drift_of(harness)
      harness.drift
    rescue StandardError => error
      Rails.error.report(error, handled: true, context: { harness: harness.slug })
      [ :unreadable ]
    end

    # A switch left open with its updater gone, that the running app will not close as done: this Brain is not the version
    # it installed, or not sound, or the switch is not one going forward (#270). One going forward that this Brain would
    # close (Update::Outcome) is not stuck.
    def stuck?(job)
      return false unless job && job["status"] == "running" && Brain::Updater::Job::OPEN.include?(job["journal"]) && !Update.job.alive?(job)

      closable = %w[ current_swapped started ].include?(job["journal"]) && job.dig("plan", "version") == Update.installed_version
      !(closable && Update.sound?)
    end

    # The memory server was not switched, and may still answer with what this Brain has not, until the sync has ended.
    # What was here before is kept, whole or not, for as long as its folder is there.
    def restored(state, at:)
      kept = Backup::Restore.kept_by(state)
      finding = if kept.nil? then finding(:restore, "ok", :done_alone, at:)
      elsif Backup::Restore::FromKept.whole?(kept.folder) then finding(:restore, "ok", :done, at:)
      else finding(:restore, "aviso", :kept_changed, at:, link: "backup")
      end
      return finding unless Backup::Restore::Outcome.memory_pending?(state)

      finding.with(level: "aviso", reason: "memory_behind", cause: "#{finding.cause} #{I18n.t("health.checks.restore.memory_behind")}")
    end

    # One whose program died after the last rename, which this Brain closes as done at its next look (Restore::Outcome).
    def sound_restore?(state)
      %w[ current_swapped started ].include?(state["journal"]) && state.dig("plan", "version") == Update.installed_version && Update.sound?
    end

    def finding(check, level, reason = level, fix: nil, link: nil, **details)
      Finding.new(check:, level:, cause: I18n.t(reason, scope: "health.checks.#{check}", **details), reason:, fix:, link:)
    end

    # What is wrong with the backup, the worst first, each with the values its words name.
    def backup_warnings(standing)
      last, whole, names = standing.last, standing.last_whole, standing.leftovers
      problem = standing.folder.problem if standing.weekly?

      [ ([ :failed, {} ] if standing.failed_run),
        ([ :folder, { problem: } ] if problem),
        ([ standing.consent_unregistered? ? :consent_unregistered : :consent, {} ] if standing.awaiting_consent?),
        ([ :off_by_another, {} ] if standing.turned_off_by_another?),
        ([ whole ? :incomplete : :none_whole, { at: backup_time(last.moment), count: last.incomplete, whole: (backup_time(whole.moment) if whole) } ] if standing.incomplete?),
        ([ :late, { at: backup_time(last.moment), days: standing.age } ] if standing.late?),
        ([ :leftovers, { count: names.size, names: names.to_sentence } ] if names.any?) ].compact
    end

    def backup_time(moment)
      moment.in_time_zone(Current.zone).strftime("%d/%m/%Y %H:%M")
    end

    # Where each file is inside the originals' folder, never the folder's own path (L-07).
    def named_strays(strays)
      listed(strays.first(STRAYS_NAMED).map { Original::Drop.shown(it) }, strays.size)
    end

    # The first of `count` names, and how many more.
    def listed(names, count)
      count > names.size ? "#{names.join(", ")} #{I18n.t("documents.drop_report.more", count: count - names.size)}" : names.to_sentence
    end

    def leftover_words(reason, leftovers)
      files = leftovers.map { I18n.t(it.draft? ? "health.checks.moves.draft" : "health.checks.moves.file", name: it.name, name_now: it.name_now, code: it.original.code) }.to_sentence
      I18n.t(reason, scope: "health.checks.moves", count: leftovers.size, files:)
    end

    def database_name(name)
      I18n.t(name, scope: "health.databases", default: name.to_s)
    end

    def size(bytes)
      if bytes >= 1.gigabyte
        I18n.t("health.sizes.gigabytes", value: format("%.1f", bytes.fdiv(1.gigabyte)).tr(".", ","))
      else
        I18n.t("health.sizes.megabytes", value: bytes / 1.megabyte)
      end
    end
end
