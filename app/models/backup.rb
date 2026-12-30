# The backup (C-11, J-04, N-12; spec/06 §6): a copy of the owner's Brain in a folder of his, every week and when he asks. A
# copy is a folder, `brain-backup-<date>-<time>`, with the database, the files its rows name, the history as text, the
# setup and a manifest; it takes that name only once it was read back whole (Backup::Work, Backup::Copy).
#
# A copy is one live job (`Run`, E-12), whoever asked: the owner, an agent relaying him, or the weekly look
# (Backup::Schedule). None of them names a folder: the one the owner chose, in person, is the only place a copy goes
# (Brain 2's #235). The door `backup` on Portas is the weekly copy's switch; one asked for needs no switch, as it stays in
# his own folder.
module Backup
  KIND = "backup"
  # Why a copy was made, as its manifest keeps it.
  WEEKLY, ASKED, BEFORE_RESTORE = "semanal", "sob-demanda", "antes-de-restaurar"

  # How far ahead of the clock a date may be before it is taken for one made while the clock was wrong.
  AHEAD = 1.hour
  # What the owner is told when he turns the weekly copy on (Backup::Consent). Words that ask for more than these take a new
  # number, and his consent again.
  TERMS = 1

  # How many documents a sentence names before it counts the rest.
  NAMED = 3

  # What stops a copy, by a key the owner's words are under (`backups.refusals`), and the values they name.
  class Refused < StandardError
    attr_reader :reason, :details

    def initialize(reason, **details)
      @reason, @details = reason.to_sym, details
      super(I18n.t(@reason, scope: "backups.refusals", **details))
    end
  end

  class << self
    # Documents as a sentence lists them: the first names, and how many more there are.
    def in_words(names, count)
      listed = names.first(NAMED).map { "“#{it}”" }
      listed << I18n.t("backups.more", count: count - listed.size) if count > listed.size
      listed.to_sentence
    end

    # The kind of a copy's live job, defined when the app is prepared (config/initializers/backup.rb). Each step finds what
    # the ones before it left and may run again after a crash in its middle; one whose leftovers are gone makes them again
    # (Backup::Work#through).
    def define
      Run.define KIND.to_sym, as: :owner_act, voice: :system, alone: ->(_arguments, but) { Backup.busy(but:) } do
        step(:database, idempotent: true) { |run| Backup::Steps.new(run).database }
        step(:files, idempotent: true) { |run| Backup::Steps.new(run).files }
        step(:events, idempotent: true) { |run| Backup::Steps.new(run).events }
        step(:settings, idempotent: true) { |run| Backup::Steps.new(run).settings }
        step(:manifest, idempotent: true) { |run| Backup::Steps.new(run).manifest }
        step(:check, idempotent: true) { |run| Backup::Steps.new(run).check }
        step(:shelve, idempotent: true) { |run| Backup::Steps.new(run).shelve }
      end
    end

    # "Fazer backup agora": a copy for whoever asks, the owner in person or an agent relaying his words; an agent alone and
    # an unattended run are refused (Run judges the kind's class). One at a time: the check and the start hold the kind's
    # lock together. A folder that cannot take a copy says so here, before a job starts. Answers the run.
    def start_now(prov: nil, source: nil)
      Autonomy::Policy.authorize("owner_act", action: "run_launched")

      Run::Lock.hold_kind(KIND) do
        Restore::Outcome.settle
        Run.refuse_beside_another(Run.kinds.fetch(KIND), {})

        folder = Folder.current.prepare
        start(why: ASKED, folder:, prov:, source:)
      end
    rescue Refused => refused
      raise Brain::Error::Validation.new(refused.message, field: "folder")
    end

    # What keeps a copy from going to work now, in words, or nil: another copy, a restore, the import of a Brain 2, or the switch from it, but
    # for the copy the switch itself makes first.
    def busy(but: nil)
      if Run.at_work(KIND, but:) then I18n.t("backups.refusals.running")
      elsif Restore.under_way? then I18n.t("backups.refusals.restoring")
      elsif Brain2::Import.at_work? then I18n.t("backups.refusals.importing")
      elsif Brain2::Switch.at_work?(but: Current.run) then I18n.t("backups.refusals.switching")
      end
    end

    # A copy's run in `folder`. The token names what this run leaves on the disk, so a run taken up again finds it, and no
    # other run, not even one of an older database put back, takes it for its own.
    def start(why:, folder:, prov: nil, source: nil)
      Run.start(KIND.to_sym, arguments: { "token" => SecureRandom.hex(8), "why" => why, "folder" => folder.to_s }, prov:, source:)
    end

    # The copy under way, or nil, for the page to show. One a crash interrupted is the owner's to take up or cancel. Whether
    # another may start is Run.at_work's to say: a canceled one goes on until its step ends.
    def active_run
      Run.where(kind: KIND, status: Run::STATUSES.values_at(:queued, :running)).order(id: :desc).to_a.find { !it.interrupted? }
    end

    def last_run
      Run.includes(:steps).where(kind: KIND).order(id: :desc).first
    end

    # Whether the weekly copy is on: the door's switch (Portas), with the owner's consent to the folder it goes to now.
    def weekly?
      weekly_door.present?
    end

    def weekly_door
      door_setting if door_setting&.open?
    end

    def door_setting
      DoorSetting.find_by(door: KIND)
    end

    # What the consent to the weekly copy is of (DoorSetting#declaration): the terms, the folder, and the service Brain sees
    # there, which the words he reads name.
    def declaration(settings = Settings.current)
      folder = Folder.current(settings)
      { terms: TERMS, folder: folder.to_s, uploads: folder.synced }
    end

    # Whether a copy ended, a restore moved on, or the door or the owner's preferences changed, from this moment to now.
    def changed_since?(moment)
      since = moment..Time.current
      [ Run.where(kind: KIND, finished_at: since), DoorSetting.where(door: KIND, updated_at: since), Preference.where(updated_at: since) ].any?(&:exists?) || Restore.job.read&.dig("updated_at").to_s.between?(moment.utc.iso8601, Time.current.utc.iso8601)
    end

    # This Brain's own mark on its copies, so it never deletes one another computer keeps in the same folder. Derived from
    # the app's own secret one way: it says nothing of it, and a restored Brain on this computer keeps it.
    def mark
      @mark ||= Rails.application.key_generator.generate_key("brain/backup/mark", 16).unpack1("H*").freeze
    end
  end
end
