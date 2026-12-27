# An export (J-03, spec/06 §4; `PUB-`): one kind, of one record, as Markdown and as the offline page, in a folder of the
# owner's computer. The files are the export, and the row says which they are (`formats`, by their digests) and never what
# they say. A new one replaces the files of the one before, which stay kept, so each can be undone and redone
# (Export::Writer, Export::Shelf).
#
# The folder is told by its digest here and by its address in the event, and in the answer to the command: no screen shows it (L-07).
class Export < ApplicationRecord
  include Codeable, Eventable

  self.code_prefix = "PUB"

  WAITING, DONE, FAILED, UNDONE = "aguardando", "feito", "falhou", "desfeito"
  STATUSES = [ WAITING, DONE, FAILED, UNDONE ].freeze
  LOCAL, DRIVE = "local", "drive"
  # Why a look may find the lock taken: over by the next one, and nothing is written while a restore runs.
  PASSING = %i[ busy restoring ].freeze

  belongs_to :previous, class_name: "Export", optional: true
  # His last yes to send it to Drive, which holds the digest of exactly what was to leave (Export::Drive).
  belongs_to :approval, optional: true

  brain2_words none: "Brain 2 kept what it shared in its own files, and none was imported"

  acts :exported, :redone, as: :owner_act, undo: ->(event, prov: nil, source: nil, **) { take_back(event, prov:, source:) }
  acts :undone, as: :owner_act, undo: ->(event, prov: nil, source: nil, **) { put_again(event, prov:, source:) }
  # The files could not go to their place after the export was recorded.
  acts :failed, as: :fact
  # Drive is beside the files: what became of one side never keeps him from undoing the other.
  acts :drive_dropped, as: :owner_act, beside: true, undo: ->(_event, prov: nil, source: nil, **) { ask_for_drive(prov:, source:) }
  acts :drive_asked, as: :owner_act, beside: true, undo: ->(_event, prov: nil, source: nil, **) { drop_drive(prov:, source:) }
  acts :drive_approved, as: :door, beside: true, irreversible: "whoever opened the Doc has read it; undoing the export asks to send the version before it to the same Doc"

  validates :kind, :formats, :destinations, :payload_digest, presence: true
  validates :status, inclusion: { in: STATUSES }

  scope :in_force, -> { where(status: [ WAITING, DONE ]) }
  # Those whose files Brain was moving when it was last heard of: under way, or cut.
  scope :moving, -> { where("json_extract(destinations, '$.local.moving')") }

  class << self
    # Writes an export and answers it. `local` is whether it goes to the folder; without it, where this kind last went.
    # `drive` is the link of the Drive folder it is to go to as well, and "" for none; without it, as this kind last did. The
    # files come first either way: Drive gets what they say, once he approves it (Export::Drive).
    def write(kind:, subject: nil, local: nil, drive: nil, prov: nil, source: nil)
      Autonomy::Policy.authorize("owner_act", action: "export_exported")
      raise "an export commits its own row before it moves a file" if connection.current_transaction.joinable?

      kind, defaults = Kind.find(kind), Defaults.current
      code = kind.subject_code(subject)
      raise Refused.new(:no_destination) unless local.nil? ? defaults.local?(kind.key) : local
      drive = drive.nil? ? defaults.drive(kind.key) : Drive.folder_in(drive)

      folder = Folder.at(defaults.folder)
      versions = versions_of(kind.key, code, folder)
      Writer.hold(versions, folder:, name: file_name(kind.key, code)) do |writer|
        # Before the files: a record that changes in between is a change to tell, and never one that goes unsaid.
        basis = kind.basis
        writer.write(kind.files(code)) { |digests, replaced| record(kind, code, folder, versions.standing, digests, replaced, basis:, drive:, prov:, source:) }
      end
    end

    # The exports that share the same files.
    def versions_of(kind, subject_code, folder)
      where(kind:, subject_code:).where("json_extract(destinations, '$.local.folder') IS ?", folder_mark(folder))
    end

    def standing = in_force.order(:id).last

    # Ends what a crash, or a folder that went away, left halfway: Brain's own step (Export::FinishJob). Only what is on record
    # as cut is looked at: whatever else changed in the folder is his.
    def finish_owed = moving.order(:id).each(&:finish)

    # The files' name, in plain lower-case letters, so no disk reads it in two ways: `brain-goal-1`, `brain-map`.
    def file_name(kind, subject_code)
      [ "brain", kind, subject_code&.downcase&.delete_prefix("#{kind}-") ].compact.join("-")
    end

    private
      def record(kind, code, folder, previous, digests, replaced, basis:, drive:, prov:, source:)
        transaction do
          formats = digests.transform_values { { "sha256" => it } }
          export = create!(kind: kind.key, subject_code: code, status: WAITING, previous:, formats:, payload_digest: Digest::SHA256.hexdigest(formats.sort.to_json),
            destinations: { LOCAL => { "folder" => folder_mark(folder), "replaced" => replaced, "moving" => true },
              DRIVE => ({ "folder" => drive, "asked" => true } if drive) }.compact)
          export.track_event :exported, prov:, source:,
            particulars: { kind: kind.key, named: (kind.title if kind.extension), basis:, subject: code, folder: folder.stored, replaced: (previous&.code if replaced.any?), drive: }.compact
          Preference.current.remember_export(kind.key, drive:)
          export
        end
      end

      def folder_mark(folder) = folder.stored&.then { Digest::SHA256.hexdigest(it) }
  end

  def drive = @drive ||= Drive.new(self)
  # The day its document says.
  def exported_on = created_at.in_time_zone(Current.zone).to_date

  # The digest of what a template made it from (Kind#basis), or nil.
  def basis = exported.particulars["basis"]

  # The text of one of its files as it was written, or nil when no file of it is there any more.
  def kept_text(extension)
    Shelf.new(folder, self.class.file_name(kind, subject_code), {}).read(extension, digests[extension])
  rescue *Writer::ERRORS => error
    raise Refused.new(Backup::Trouble.of(error, folder:, disk: nil))
  end

  # Não enviar: he takes back what he asked, so nothing waits for his yes. What is on Drive stays there.
  def drop_drive(prov: nil, source: nil)
    raise Refused.new(:drive_not_asked, field: "drive") unless drive.asked?
    raise Refused.new(:drive_at_work, field: "drive") if drive.at_work?

    transaction do
      update!(destinations: destinations.deep_merge(DRIVE => { "asked" => false }))
      track_event :drive_dropped, prov:, source:
    end
  end

  # Its kind in words. An extension's is called as it was when he exported, though it be off, gone or changed since.
  def kind_title
    @kind_title ||= Kind::CORE.key?(kind) ? Kind.find(kind).title : exported.particulars["named"] || Kind.known.find { it.key == kind }&.title || kind
  end

  # In Revisão while it waits to go to Drive (E-09). Every page counts the queue, so what takes reading its file or its goal
  # again is the open item's alone (ReviewQueue::Item#payload and #notes).
  def review_item
    ReviewQueue::Item.new(kind: "export", code:, title: review_title,
      why: Gate::Line.say("exports.review.why"), effect: nil, prov: nil, source: nil, occurred_on: exported_on, batch_acceptable: false, door: true, record: self)
  end

  def digests = formats.transform_values { it["sha256"] }

  def waiting? = status == WAITING
  def failed? = status == FAILED

  # The extensions whose file this export took the place of.
  def replaced = destinations.dig(LOCAL, "replaced").to_a

  # Which version each place is to have, as the database has this change: its own, or what it had replaced.
  def target
    status.in?([ WAITING, DONE ]) ? digests : previous&.digests.to_h.slice(*replaced)
  end

  def folder = @folder ||= Folder.at(exported.particulars["folder"])
  def file_name(extension) = "#{self.class.file_name(kind, subject_code)}.#{extension}"

  def move! = update!(destinations: destinations.deep_merge(LOCAL => { "moving" => true }))
  def moved! = update!(destinations: destinations.deep_merge(LOCAL => { "moving" => false, "waits" => nil }), status: waiting? ? DONE : status)

  # The files did not go to their place: this version stands no more. Brain says so, whoever asked for the export.
  def give_up
    Current.set(presence: "system", actor_kind: nil, actor_name: nil, quote: nil) do
      transaction do
        update!(status: FAILED)
        track_event :failed
      end
    end
  end

  # Before the undo's transaction (Event#prepare_undo): the lock, whether it can be done, and the change on record.
  def prepare_undo(event)
    worded(event) do
      held = writer.take
      begin
        reload
        refuse_out_of_turn
        coming_back = status == UNDONE ? digests : previous&.digests.to_h.slice(*replaced)
        raise Refused.new(:previous_gone) unless held.worded { coming_back.all? { |extension, digest| held.shelf.holds?(extension, digest) } }
        held.announce(self)
        held
      rescue StandardError
        held.discard
        raise
      end
    end
  end

  # One that cannot be ended now says why in the log, once for each reason, and never stops the look at the others.
  def finish
    writer.take.discard
  rescue Refused => refused
    note_wait(refused.reason) unless refused.reason.in?(PASSING)
  rescue StandardError => error
    Rails.error.report(error, handled: true)
  end

  private
    def exported = @exported ||= events.find_by!(action: "export_exported")

    def review_title
      kind = Gate::Line.id(kind_title)
      subject_code ? Gate::Line.say("exports.review.title", kind:, subject: Gate::Line.id(subject_code)) : Gate::Line.say("exports.review.title_alone", kind:)
    end

    # Read again under the write lock, since another process may have ended the change meanwhile.
    def note_wait(reason)
      with_lock do
        if destinations.dig(LOCAL, "moving") && destinations.dig(LOCAL, "waits") != reason.to_s
          update!(destinations: destinations.deep_merge(LOCAL => { "waits" => reason }))
          logger.warn("brain: #{code}'s files wait for a look that can end them (#{reason})")
        end
      end
    end

    def versions = self.class.versions_of(kind, subject_code, folder)
    def writer = Writer.new(versions, folder:, name: self.class.file_name(kind, subject_code))

    # An undo takes back the version that stands. A redo puts one over the version it had replaced, and over no other.
    def refuse_out_of_turn
      standing = versions.standing
      under = status == UNDONE ? previous : self

      if standing != under
        raise Refused.new(:other_stands, code: standing.code) if standing && (under.nil? || standing.id > under.id)
        raise Refused.new(:previous_undone, code: under.code)
      end
    end

    def ask_for_drive(prov:, source:)
      transaction do
        update!(destinations: destinations.deep_merge(DRIVE => { "asked" => true }))
        track_event :drive_asked, prov:, source:
      end
    end

    def take_back(event, prov:, source:) = change(event, :undone, UNDONE, prov:, source:)
    def put_again(event, prov:, source:) = change(event, :redone, DONE, prov:, source:)

    # The files move inside the transaction: refused by the disk, the row says what it said, and the writer takes them back.
    def change(event, verb, status, prov:, source:)
      held = event.prepared_undo || raise("the undo of an export goes through Event.undo_together, which has it on record first")

      worded(event) do
        transaction do
          update!(status:)
          verb == :undone ? track_event(:undone, prov:, source:) : track_event(:redone, prov:, source:)
          held.worded { held.finish(self) }
        end
      end
    end

    def worded(event)
      yield
    rescue Refused => refused
      event.refuse_undo_with(:export, why: refused.message)
    end
end
