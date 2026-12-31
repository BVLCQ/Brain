# A check's fix (B-07, spec/08 §6): the button on Saúde's card, what it does, whether "Corrigir tudo o que é seguro" may
# run it, and its undo or why it has none (ADR-0003: a fix is an owner act). Each fix records its event, which Event#undo
# routes back here (`act_of`), so the undo registry holds for fixes as it does for the Core's verbs.
#
# Safe means it deletes nothing, writes over nothing the owner made, and needs no decision of his: it may run alone in
# the bulk fix. One that sets the owner's files aside, or picks between two of his, is not safe.
class Health::Fix
  attr_reader :check, :safe, :act

  class << self
    def [](check)
      registry.fetch(check.to_s)
    end

    def registry
      @registry ||= {}
    end

    # Declares the fix of a check, with its undo or why it is irreversible, exactly one of the two. `kind` is who may run it
    # (Autonomy::Policy). One `in_batches` commits as it goes: a transaction around it would keep every save waiting.
    def define(check, safe:, undo: nil, irreversible: nil, kind: "owner_act", in_batches: false, &run)
      unless undo.nil? ^ irreversible.blank? && (undo.nil? || undo.lambda?) && run
        raise ArgumentError, "#{check}'s fix declares its inverse or why it is irreversible, not both (ADR-0003)"
      end

      registry[check.to_s] = new(check.to_s, safe:, run:, in_batches:, act: Eventable::Act.new(kind:, undo:, irreversible: irreversible.presence, decided: false))
    end

    # The declaration behind a fix's event (`health_originals_repaired`), as Eventable's act_of answers for a model.
    def act_of(action)
      action.to_s.match(/\Ahealth_(\w+)_repaired\z/) { registry[it[1]]&.act }
    end

    # A fix that is not safe is his own press, and so is its undo.
    def refuse_unless_his(check)
      raise Brain::Error::ForbiddenPresence, I18n.t("health.fixes.in_person", check: I18n.t(check, scope: "health.labels")) unless Current.voice == "owner"
    end

    # Records an event of the health area, an owner act unless the fix says otherwise: a fix's, or its undo's, which points back at the fix
    # (Current.undoing). The undo records first, so a refusal leaves the files as they are.
    def track(action, particulars: {}, kind: "owner_act")
      Autonomy::Policy.authorize(kind, action:)
      # How his relayed words came in, as Eventable's own events say (D-06); an undo carries the fix's particulars, never its `via`.
      particulars = particulars.stringify_keys.except("via").merge({ "via" => (Current.via if Current.voice == "relay") }.compact)
      prov, source = Eventable::DEFAULT_PROVENANCE.fetch(Current.voice, Eventable::DEFAULT_PROVENANCE["system"])
      Event.create! action:, eventable_type: name, particulars:, prov:, source:, occurred_on: Current.today,
        undoes_event: Current.undoing, presence: Current.presence, actor_kind: Current.actor_kind, actor_name: Current.actor_name,
        quote: Current.quote
    end
  end

  def initialize(check, safe:, run:, act:, in_batches: false)
    @check, @safe, @run, @act, @in_batches = check, safe, run, act, in_batches
  end

  def safe? = safe

  def action = "health_#{check}_repaired"

  def label
    I18n.t(check, scope: "health.fixes.labels")
  end

  # Runs the fix for whoever speaks now: the owner, or an agent relaying him (ADR-0003, class 3), but for a fix that is a
  # fact, which anybody may run. It answers the
  # particulars its event keeps, or nil when there was nothing to fix.
  def run(machine)
    Autonomy::Policy.authorize(act.kind, action:)

    @in_batches ? run_and_track(machine) : Event.transaction { run_and_track(machine) }
  rescue SystemCallError, SQLite3::Exception, ActiveRecord::StatementInvalid, ActiveSearch::Error => error
    Rails.error.report(error, handled: true, context: { health_fix: check })
    raise Brain::Error::Validation.new(I18n.t(Search.caused_by?(error, Search::DAMAGED) ? "health.fixes.beyond" : "health.fixes.failed", check: I18n.t(check, scope: "health.labels")), field: "check")
  end

  private
    def run_and_track(machine)
      if (particulars = @run.call(machine))
        self.class.track(action, particulars: particulars.merge(check:), kind: act.kind)
      end
    end
end

# The fixes, one per check that has one; the checks without (agents, sources) link to the screen that fixes them, and the
# disk's and the clock's say what only the owner's system can change: a cache Brain cleared would free no disk. Each answers the particulars its event keeps, or nil when nothing was wrong.
Health::Fix.define :instance, safe: true,
    irreversible: "the data folder becomes the owner's alone again; Brain never opens it to others" do |machine|
  before = machine.data_dir_mode
  next if before == 0o700 && machine.data_dir_writable?

  machine.protect_data_dir
  { "mode_before" => before&.to_s(8) }
end

# Not safe: a database that failed the quick check has a structural fault, and REINDEX allocates pages from the very
# structures that may be damaged. So the owner asks for it, and a consistent copy of each broken database is kept first,
# in storage-set-aside/<stamp>/ beside storage/. When SQLite refuses that copy, nothing runs and the owner reads why: the
# live files are never copied another way (issue #89, Health::Machine#keep_copy). Putting the copy back means replacing a
# file a running Brain holds open, which is unsafe, so the fix is irreversible, and the copy is the way back: Saúde's text
# says where it is.
Health::Fix.define :database, safe: false,
    irreversible: "the rebuild rewrites the database in place under the running Brain, which cannot take a file put back " \
      "under it: the copy kept before it, in storage-set-aside/<date and time>/ beside storage/, is the owner's way back, with Brain closed" do |machine|
  broken = machine.databases.keys.reject { machine.quick_check(it) == "ok" }
  next if broken.empty?

  folder = machine.data_dir.join(Brain::StorageLocation::SET_ASIDE, Time.current.utc.strftime("%Y%m%d-%H%M%S"))
  kept = broken.flat_map { machine.keep_copy(it, folder) }
  broken.each { machine.reindex(it) }
  { "databases" => broken, "copy" => folder.relative_path_from(machine.data_dir).to_s, "files" => kept }
rescue Health::Machine::CopyRefused => error
  Rails.error.report(error, handled: true, context: { health_fix: "database" })
  database = I18n.t(error.database, scope: "health.databases", default: error.database.to_s)
  raise Brain::Error::Validation.new(I18n.t(error.reason, scope: "health.fixes.copy_refused", database:), field: "check")
end

# A fact, not an owner act: it writes only what Brain made from the records, so anybody may run it, and the daily job does
# (Search::RepairJob).
Health::Fix.define :search, safe: true, kind: "fact", in_batches: true,
    irreversible: "the search is made from the records, which it does not touch: there is nothing of anybody's to put back" do |machine|
  damaged = Search::Standing.damaged?(machine)
  counts = Search.repair(damaged:)
  { "damaged" => (true if damaged), **counts.stringify_keys }.compact if damaged || counts.values_at(:written, :removed).any?(&:positive?)
end

Health::Fix.define :originals, safe: true,
    undo: ->(event, **) { track("health_originals_undone", particulars: event.particulars).then { Original.put_aside(event.particulars["moves"]) } } do |_machine|
  moves = Original.put_back_missing_files
  { "moves" => moves } if moves.any?
end

# Not safe: it changes names in the owner's own folders. It deletes nothing of his: a file on its way out gets its own name
# back, unless another took it, and Brain's unfinished draft of one on its way back goes.
Health::Fix.define :moves, safe: false,
    irreversible: "the owner's file has its own name again, where he left it, and Brain keeps its copy" do |_machine|
  leftovers = Original::MoveLeftover.all
  next if leftovers.empty?

  raise Brain::Error::Validation.new(I18n.t("health.fixes.moves_restoring"), field: "check") if Backup::Restore.unsettled?

  settled = leftovers.select(&:settle)
  raise Brain::Error::Validation.new(I18n.t("health.fixes.moves_occupied"), field: "check") if settled.empty?

  { "originals" => settled.map { it.original.code }.uniq }
end

# Not safe: it sets aside a copy of the owner's databases, which only he decides.
Health::Fix.define :storage, safe: false,
    undo: ->(event, machine: Health::Checks.machine, **) { refuse_unless_his("storage"); track("health_storage_undone", particulars: event.particulars).then { machine.storage_location.restore!(event.particulars["moves"]) } } do |machine|
  moves = machine.storage_location.set_aside!(Time.current.utc.strftime("%Y%m%d-%H%M%S"))
  { "moves" => moves } if moves.any?
end

Health::Fix.define :service, safe: true,
    irreversible: "the login service is how Brain opens when the owner logs in; Desinstalar is what removes it" do |machine|
  next unless machine.service == :disabled

  raise Brain::Error::Validation.new(I18n.t("health.fixes.service_refused"), field: "service") unless machine.enable_service
  {}
end

# Not safe: a repair may download an image, recreate the memory server or make the system ask for the owner's password,
# so the owner asks for it. It starts the live job of the repair Brain's watch named (Memory::Runtime::Kinds), unless a
# memory job is already running.
Health::Fix.define :memory, safe: false,
    irreversible: "a repair is a live job: Cancelar o trabalho stops it before its next step, and what each step did stays done" do |_machine|
  watch = Memory::Runtime::State.new(Memory::Runtime.machine.data_dir).watch
  repair = watch["repair"].presence || watch.dig("decider", "repair")
  next if repair.blank? || Memory::Runtime::Kinds.running?

  { "repair" => repair, "run" => Run.start(Memory::Runtime::Kinds.for_repair(repair)).id }
end
