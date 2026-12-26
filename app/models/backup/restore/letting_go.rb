# Letting a Brain that a restore kept go, for good (C-11, P6-05d, ADR-0025 item 29): the owner's in person, one kept folder at a
# time, and with no way back, as that folder is the only whole copy of it.
#
# There is no row for a kept Brain, so its folder's name says how far the act has come, and doubt never deletes:
#
#   kept-<id>              kept, whole
#   releasing-<id>-<act>   set aside inside the act's transaction. With the event of this very act it goes on; with none (a
#                          rollback, a kill) it goes back to its name, whole: an event of an earlier act says nothing of it
#   released-<id>          the event is on the disk: what is left of it is erased, whichever database runs by then
#
# The names are settled under the backup's lock, as everything of a restore (Backup::Restore::Outcome.settle). The erasing asks
# for no lock, and one that a disk refuses is said (Health::Checks.kept) and tried again: nothing waits for it.
module Backup::Restore::LettingGo
  ACTION = "restore_kept_deleted"
  IRREVERSIBLE = "the kept folder was the only whole copy of that Brain, and keeping another would free no space"
  KEPT = /\Akept-\h{12}\z/

  # What an earlier one left: how many files and bytes are still to be erased, and the folders that could not go back.
  Left = Data.define(:files, :bytes, :stranded)

  class << self
    # What Backup::Restore::LettingGo::Plan says goes, once he is there in person (`by`, Backup::InPerson).
    def call(plan, by:)
      raise ArgumentError, "letting a kept Brain go is the owner's in person (Backup::InPerson)" unless by.instance_of?(Backup::InPerson)

      by.spend
      Backup::Restore.exclusively do
        refuse_for_now
        ApplicationRecord.transaction do
          act = SecureRandom.hex(6)
          set_aside plan, act
          record plan, act
        end
      end
    end

    # What a cut left between two names, by whoever holds the backup's lock.
    def settle
      folders("releasing").each { |folder, id, act| confirmed?(id, act) ? release(folder, id) : put_back(folder, id) }
    end

    # Takes what was let go off the disk. What stays is tried again at the next look (Backup::TickJob).
    def erase
      folders("released").each do |folder,|
        Backup::Eraser.new(folder).call
      rescue SystemCallError => error
        Rails.error.report(error, handled: true)
      end
    end

    # nil when there is nothing left: a folder may go while this looks at it.
    def left
      aside = folders("releasing")
      going = [ *folders("released"), *aside.select { |_, id, act| confirmed?(id, act) } ].filter_map do |folder,|
        Backup::Restore::LettingGo::Proof.new(folder).sizes
      rescue Errno::ENOENT
        nil
      end
      lost = stranded(aside)
      Left.new(files: going.sum(&:size), bytes: going.sum(&:sum), stranded: lost) if going.any? || lost.positive?
    end

    private
      # How many of these are out of their place with nobody at it. While the backup's lock is held an act may be half way, or the
      # look that settles them; one that ended before the lock was asked for has left its name by now, or has its event.
      def stranded(aside)
        return 0 if aside.empty? || Run::Lock.kind_held?(Backup::KIND)

        aside.count { |folder, id, act| folder.exist? && !confirmed?(id, act) }
      end

      def refuse_for_now
        key = if !Backup::Restore.availability.call then :unavailable
        elsif Backup::Restore.under_way? || Backup::Restore.unsettled? then :letting_go_restoring
        elsif Run.at_work(Backup::KIND) then :letting_go_copying
        end
        raise Brain::Error::Validation.new(I18n.t(key, scope: "restores.refusals"), field: "base") if key
      end

      # Out of its name first, where nobody finds it, and judged again there: what he confirmed is what goes, or nothing does.
      def set_aside(plan, act)
        aside = place("releasing", "#{plan.id}-#{act}")
        ApplicationRecord.current_transaction.tap do |transaction|
          transaction.after_commit { go_on }
          transaction.after_rollback { put_back(aside, plan.id) if aside.directory? }
        end
        move(plan.origin.folder, aside)
        raise Backup::Restore::Refused, :kept_changed unless Backup::Restore::LettingGo::Proof.new(aside).then { it.judge && it.seal == plan.proof.seal }
      rescue SystemCallError => error
        raise Backup::Restore::Refused.new(:kept_stays, error.class.name)
      end

      def record(plan, act)
        Event.create! action: ACTION, eventable_type: Backup::Restore.name, prov: "declarado", source: "painel", occurred_on: Current.today,
          presence: Current.presence, actor_kind: Current.actor_kind, actor_name: Current.actor_name,
          particulars: { kept: plan.origin.name, act:, at: plan.until_when, bytes: plan.proof.bytes, files: plan.proof.files, safety: plan.safety&.name }.compact
      end

      def go_on
        settle
        Backup::SettleRestoreJob.perform_later
      end

      def confirmed?(id, act)
        Event.where(action: ACTION).exists?([ "json_extract(particulars, '$.kept') = ? AND json_extract(particulars, '$.act') = ?", "kept-#{id}", act ])
      end

      # Never before the event is on the disk itself: a power loss could still take a commit back (Original::Shelf::Disk).
      def release(folder, id)
        Original::Shelf.durable.commit
        move(folder, place("released", id))
      rescue SystemCallError, Original::Shelf::Disk::Busy, ActiveRecord::StatementInvalid => error
        Rails.error.report(error, handled: true)
      end

      def put_back(folder, id)
        move(folder, place("kept", id))
      rescue SystemCallError => error
        Rails.error.report(error, handled: true)
      end

      # Nothing is ever put in the place of what is there.
      def move(from, to)
        raise Errno::EEXIST, to.basename.to_s if to.exist? || to.symlink?

        Original::Shelf.durable.rename(from, to)
      end

      def place(state, id) = Backup::Restore.directory.join("#{state}-#{id}")

      # The real folders of a name only this makes, each with its id and, for one set aside, the act that did it.
      def folders(state)
        Backup::Restore.directory.glob("#{state}-*").filter_map do |folder|
          [ folder, $1, $2 ] if folder.basename.to_s =~ (state == "releasing" ? /\Areleasing-(\h{12})-(\h{12})\z/ : /\A#{state}-(\h{12})\z/) && folder.lstat.directory?
        rescue Errno::ENOENT
          nil
        end
      rescue SystemCallError
        []
      end
  end
end
