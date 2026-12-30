# A restore (C-11, spec/06 §6): another Brain in place of the one that runs, databases and files together, and the way back.
# It comes from a copy in the owner's folder, from the Brain a restore before kept, or from his Brain 2 (FromImport).
#
# It is one live job, a file as the update's is (Brain::Updater::Restore::Job), since the databases themselves change. Its
# first half runs here, beside the Brain that goes on working, and nothing of that Brain changes in it (Preparation); the
# detached program does the switch (Brain::Updater::Restore::Switcher).
#
# Only the owner in person starts one: he is an argument (`by:`, Backup::InPerson), and there is no command. Configurações ›
# Backup starts it, behind the gate that says what it does (Backup::Restore::Plan).
class Backup::Restore
  IRREVERSIBLE = "the Brain that was there is kept whole, and going back to it is the same switch the other way, the owner's in person, not an undo, for as long as he keeps it"

  # Why a restore stopped with nothing changed, by a key the owner's words are under (`restores.reasons`). `detail` is for the
  # log, and never names a document.
  # `said`, when there are, are the words themselves, for a reason that only what stopped it can give.
  class Refused < StandardError
    attr_reader :reason, :said

    def initialize(reason, detail = nil, said: nil)
      @reason, @said = reason.to_sym, said
      super(detail || reason.to_s)
    end
  end

  # An installed Brain, with its folders and the program beside it; a checkout has nothing to switch.
  class_attribute :availability, default: -> { Update::Apply.available? }

  class << self
    # Its events' declarations, as Eventable's act_of answers for a model.
    def act_of(action)
      case action.to_s
      when "restore_started" then Eventable::Act.new(kind: "owner_act", undo: nil, irreversible: IRREVERSIBLE, decided: false)
      when LettingGo::ACTION then Eventable::Act.new(kind: "owner_act", undo: nil, irreversible: LettingGo::IRREVERSIBLE, decided: false)
      when "restore_applied", "restore_rolled_back", "restore_failed", Closing::ACTION then Eventable::Act.new(kind: "fact", undo: nil, irreversible: nil, decided: false)
      end
    end

    def data_dir = Health::Checks.machine.data_dir
    def directory = data_dir.join(Brain::Updater::Restore::Job::DIRECTORY)
    def job = Brain::Updater::Restore::Job.new(directory)

    def under_way? = job.running?

    # Until what the last one came to is told, nothing that waits in these databases is asked for again (Run.requeue_waiting).
    def unsettled? = job.read.then { it.present? && !it["settled"] }

    # The first start on the databases a switch put in place, before Brain answers a request or runs a job (config/initializers/
    # backup.rb): what waited or ran in them, days ago, is closed, and what he had off, or set otherwise, is as he had it (Closing).
    # Both or neither. Never on today's own, back where they were, nor what he started on them before a second start.
    def arrive
      return unless arrived?(state = job.read)

      # Not told live: no page listens before Brain answers, and what goes off has a link to its undo, which has no route yet. They are
      # not to be drawn early: `/cable` would be left out, and the routes of Active Storage that Brain keeps shut would open.
      Event.suppressing_turbo_broadcasts do
        ApplicationRecord.transaction do
          Closing.settle(state)
          Run.close_restored(untouched_since: left_at(state))
        end
      end
    end

    # Whether the databases that are live are the ones this job brought, and nobody was told yet.
    def arrived?(state)
      state.present? && !state["settled"] && state["status"].in?(%w[ running succeeded ]) && state["journal"].in?(%w[ current_swapped started done ])
    end

    # When the Brain that was there stopped: what is older than it, in the databases that came, came with them.
    def left_at(state) = (Time.iso8601(state["left_at"]) if state["left_at"])

    # What the last restore came to is told, and what follows it done, by the first start after it (config/initializers/
    # backup.rb) and by the five-minute look, whichever comes first.
    def settle_later(**)
      state = job.read
      Backup::SettleRestoreJob.set(**).perform_later if state && !state["settled"]
    end

    # The backup's lock, for whoever starts a restore inside a transaction of its own (the page's gate): taken before the
    # transaction, so nobody who holds it waits for the database meanwhile, and once, as a lock taken twice waits for itself.
    def exclusively
      return yield if ActiveSupport::IsolatedExecutionState[:restore_exclusively]

      Run::Lock.hold_kind(Backup::KIND) do
        ActiveSupport::IsolatedExecutionState[:restore_exclusively] = true
        Outcome.settle
        yield
      ensure
        ActiveSupport::IsolatedExecutionState[:restore_exclusively] = nil
      end
    end

    # The copies newer than the Brain a restore put in place, by name, with that Brain's date: what is only in them has no row
    # in its database, so the pruning's rule does not see it. They stay until the owner deletes them.
    def newer_copies
      Event.where(action: "restore_applied").order(:id).each_with_object({}) do |event, copies|
        Array(event.particulars["newer"]).each { copies[it] = event.particulars["at"] }
      end
    end

    # Whether this database took the place of another after `moment`, by a restore or an import.
    def since?(moment) = Event.where(action: "restore_applied").exists?(created_at: moment..)

    # The date, in words, of the oldest copy a restore since `moment` put in place, or nil when none did. What went out after it,
    # to somewhere Brain does not see, is there and is not on record here. An import is of no copy (Brain2::Import.came_since).
    def came_back_from(since:)
      dates = Event.where(action: "restore_applied", created_at: since..).order(:id).filter_map { it.particulars["at"] unless it.particulars["import"] }
      dates.min_by { |at| Time.strptime(at, "%d/%m/%Y %H:%M") rescue Time.at(0) }
    end

    # The copies no backup takes away, by name: those newer ones, and, of a restore under way or not told yet, the one it comes
    # from and the ones newer than that, which no event says yet.
    def held_copies
      state = job.read
      plan = state["plan"] if state && (under_way? || arrived?(state))
      [ *newer_copies.keys, *plan&.values_at("copy", "newer") ].flatten.compact.uniq
    end

    # The Brain the last switch left kept, whatever is in its folder now, or nil once the folder is gone.
    def kept_by(state)
      folder = directory.join("kept-#{state["id"]}")
      FromKept.new(folder) if folder.directory?
    end

    # The copy of this name in the owner's folder takes the place of today's Brain.
    def from_copy(name, by:) = start(FromCopy.find(name), by:)

    # "Voltar para a anterior": the Brain a restore kept, of this name (`kept`), comes back.
    def back_to(name, by:) = start(FromKept.find(name), by:)

    # A Brain made anew from his Brain 2 takes the place of today's (`import`, as Backup::Restore::ImportPlan gives it).
    def from_import(import, by:) = start(FromImport.new(import), by:)

    # The Brains restores kept, whole, newest first: what there is to go back to.
    def kept = FromKept.all

    private
      # Starts the job and answers it. One at a time, and never beside a copy, an update or a send to Drive.
      def start(origin, by:)
        raise ArgumentError, "a restore is the owner's in person (Backup::InPerson)" unless by.instance_of?(Backup::InPerson)

        owner = by.spend
        exclusively do
          refuse_for_now :unavailable unless availability.call
          refuse_for_now :running if job.running? || job.unsettled?
          refuse_for_now :updating if Update.job.running? || Update.job.unsettled?
          refuse_for_now :copying if Run.at_work(Backup::KIND)
          refuse_for_now :importing if Brain2::Import.at_work?
          refuse_for_now :switching if Brain2::Switch.at_work?
          # What it writes on Drive, or in his calendar, would be known to the Brain that leaves alone (Doors::Apart).
          refuse_for_now :sending if Run.at_work([ Export::Drive::RUN, Doors::Calendar::Sending::RUN, *Doors::Folder::Sending::TOGETHER ])
          refuse_for_now :removing if Doors::Calendar::Removal.at_work?

          open_job(origin, owner)
        end
      rescue Brain::Updater::Job::Busy
        refuse_for_now :running
      end

      def open_job(origin, owner)
        plan = { "version" => Update.installed_version, "name" => File.basename(File.readlink(Update.app_dir.join("current"))), "by" => owner, "memory" => Memory.reach,
          "core" => Backup::Copy.core(ActiveRecord::Base.connection_db_config.database), "packages" => Packages.here, "brought" => origin.brought, **origin.plan }
        job.start(plan)
        Event.create! action: "restore_started", eventable_type: name, particulars: origin.plan.slice("at"), prov: "declarado", source: "painel",
          occurred_on: Current.today, presence: Current.presence, actor_kind: Current.actor_kind, actor_name: Current.actor_name
        Backup::RestoreJob.perform_later
        job.read
      rescue StandardError
        job.finish(:failed, reason: :unexpected)
        raise
      end

      def refuse_for_now(key) = raise(Brain::Error::Validation.new(I18n.t(key, scope: "restores.refusals"), field: "base"))
  end
end
