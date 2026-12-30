# An export's way to Google Drive (J-03, J-09; spec/06 §4; ADR-0029 items 4 to 6 and 16 to 21): what would leave now, why it
# cannot, his yes to it, and the run that takes it there. The export keeps only that he asked for it and the folder; where it
# stands is worked out from the runs of its Doc (Export::Doc), so a stop between any two steps leaves nothing to put right.
#
# What leaves is the export's own Markdown, read again from the folder and compared with the digest on record: the goal may
# have changed since, and what he approves is still the export.
class Export::Drive
  DOOR = "docs"
  RUN = "export_send"
  # The file a send holds while its agent is at work, which a restore looks for before it switches (Original::MoveLock).
  LOCK = "envio-ao-drive"
  FOLDER = %r{\Ahttps://drive\.google\.com/(?:drive/(?:u/\d{1,2}/)?folders/|open\?id=)([A-Za-z0-9_-]{10,200})(?:[/?&#]\S*)?\z}

  class << self
    # The kind of live job that sends one: under the voice that approved it, and one at a time, so no two reach one Doc.
    # Safe to take up again: `deliver` finds what the run before did, or that nothing confirms it, and never sends twice.
    def define
      Run.define RUN.to_sym, as: :door, alone: ->(_arguments, but) { busy(but:) } do
        step(:send, idempotent: true) { |run| Export.find(run.arguments.fetch("export")).drive.deliver(Approval.find(run.arguments.fetch("approval")), run.arguments["digest"]) }
      end
    end

    # What a send may not work beside, in words, or nil:
    #
    # - another send, of any export: two could reach one Doc, and the second would go by what the first is changing;
    # - a restore, until what it came to is told. The Doc would be written, and the only Brain that knows it would be the one put
    #   away: the one that comes would make a second Doc in silence. So a restore waits for a send too (Backup::Restore);
    # - an update, which stops Brain: cut in the middle, the send costs him a look at Drive and another yes;
    # - the import of a Brain 2, which holds the database: what the send did could not be written down.
    #
    # Beside the rest it goes. A copy only reads, and one made meanwhile says what is true, that nothing confirms the send. An
    # Auto-sync opens no door, and what it changes in the record is not in the text he approved. A door's agent reaches neither
    # Brain nor its memory, and has a config of its own, so neither the memory's work nor connecting an agent touches it.
    def busy(but: nil)
      reason = Run.at_work(RUN, but:) ? :drive_at_work : { restoring: :drive_restoring, updating: :drive_updating, importing: :drive_importing, switching: :drive_switching }[Doors::Apart.trouble]
      I18n.t(reason, scope: "exports.refusals") if reason
    end

    # The id in a folder's link; nil for no link at all.
    def folder_in(link)
      link.strip[FOLDER, 1] || raise(Export::Refused.new(:drive_link, field: "drive")) if link.present?
    end

    # Whether his door lets one be sent, or would after he looks at what changed in it.
    def open? = (door = DoorSetting.find_by(door: DOOR)).present? && (door.open? || door.consent_void?)

    # Those he asked to send that wait for his yes, for Revisão.
    def waiting = Export.in_force.where("json_extract(destinations, '$.drive.asked')").order(:id).select { it.drive.waiting? }
  end

  def initialize(export)
    @export = export
  end

  def folder = @export.destinations.dig(Export::DRIVE, "folder")
  def asked? = @export.destinations.dig(Export::DRIVE, "asked") == true
  def doc = @doc ||= Export::Doc.new(@export.kind, @export.subject_code)

  # The Doc has this export's text, as the last run found it, and no send since went unconfirmed. An export made after that run
  # asks for a new look, though its text be the same: the Doc may have changed there since.
  def there? = doc.md == @export.text_digest && doc.export_id >= @export.id && !doc.unsure
  def waiting? = asked? && stands? && !there? && !at_work?
  # The export of its kind and record that counts, whichever folder its files are in: the Doc is one for them all.
  def stands? = Export.in_force.where(kind: @export.kind, subject_code: @export.subject_code).maximum(:id) == @export.id
  def at_work? = (run = Run.at_work(RUN)).present? && run.arguments["export"] == @export.id
  def last_run = Run.where(kind: RUN).where("json_extract(arguments, '$.export') = ?", @export.id).order(:id).last

  # Where it is, as its page says it: on the Doc, on its way, waiting for him, held by what he has to put right first, or none of
  # them; then whether the Doc still has
  # what an undo took back from here, or may have it, by a send of it that nothing confirms.
  def standing
    if there? then stands? ? "there" : "still_there"
    elsif at_work? then "at_work"
    elsif waiting? then trouble ? "held" : "waiting"
    elsif doc.unsure && doc.unsure_id == @export.id then "unsure"
    else asked? ? "not_standing" : "not_asked"
    end
  end

  # That in words, for every place that says it (`scope` holds one for each), with what stands in the way of one held; "" where
  # there is nothing to say.
  def told(scope) = I18n.t(standing, scope:, why: trouble, default: "")

  # Exactly what the agent is handed, the export's own code included, so no two exports' payloads are the same. The Doc there is
  # one of is rewritten in place, at the revision Brain last saw; the folder is only for a new one, made when there never was
  # one, or when the last look did not find it and it is still not there.
  def payload
    @payload ||= { "kind" => Doors::Attempt::DRIVE_DOC, "export" => @export.code, "title" => Export.file_name(@export.kind, @export.subject_code),
      "folder" => (folder if doc.id.nil? || doc.gone?), "document" => doc.id, "expects" => doc.revision, "create_if_gone" => doc.gone?, "content" => content }
  end

  # The payload as a person reads it, one line of the text a line.
  def shown = payload.merge("content" => payload["content"].split("\n", -1))

  # The same, line by line, for whoever relays it; nil while nothing can leave.
  def text = (JSON.pretty_generate(Approval.canonical(shown)) unless trouble)

  # The same as a page draws it; nil while nothing can leave.
  def document = (Gate::Document.of(shown, destination:) unless trouble)

  # Where it goes, by which agent, whose account it is, and after which run that nothing confirms: a yes given before that run ended,
  # or to another agent, is not a yes to this.
  def destination
    where = I18n.t(doc.id ? (doc.gone? ? :back_or_new : :same) : :new, scope: "exports.drive.destination", id: doc.id, folder:)
    where = I18n.t("exports.drive.destination.after", where:, run: doc.unsure.id) if doc.unsure
    agent ? I18n.t("exports.drive.destination.by", where:, agent: agent.name) : where
  end

  # What an agent shows him and sends back with his words, so they are a yes to this and to nothing newer.
  def digest = Approval.digest([ destination, shown ])

  # What he has to know before he says yes, the most serious first.
  def warnings
    @warnings ||= [ *unknown_docs, *worries.map { Gate::Line.say("exports.drive.warnings.#{it}") } ].compact
  end

  # Whether the record says something else by now than this export does. nil when Brain cannot tell: a text it cannot make
  # again, or an extension that is off or gone, or fails. A package's template is never rendered to know it: what it would be
  # made from now is compared with what the export was made from.
  def changed?
    kind = Export::Kind.on.find { it.key == @export.kind } or return
    return @export.basis && kind.basis(@export.subject_code) != @export.basis if @export.basis || !kind.coded?

    now = kind.markdown(@export.subject_code, on: @export.exported_on)
    now && Digest::SHA256.hexdigest(now) != @export.text_digest
  rescue Brain::Error
    kind.extension.nil? || nil
  rescue StandardError => error
    raise unless kind&.extension

    Rails.error.report(error, handled: true)
    nil
  end

  # What an open item of Revisão says of it: what stands in its way, or else the warnings.
  def notes = trouble ? [ Gate::Line.ours(trouble) ] : warnings

  # Why it cannot be sent now, in his words, or nil.
  def trouble
    refuse_unready
    nil
  rescue Brain::Error => refused
    refused.message
  end

  # How the last run ended, when it did not get there: its step's words.
  def last_words
    step = last_run&.steps&.find { it.failed? || it.running? }
    step.message.presence || I18n.t("runs.interrupted_step") if step && !there? && !at_work?
  end

  # His yes to the payload as it is (the gate's, ADR-0003), and the run it starts once this commits.
  def approve(digest: nil, prov: nil, source: nil)
    refuse_unready
    refuse(:drive_digest) if Current.relaying? && digest != self.digest

    @export.transaction do
      @export.track_event :drive_approved, prov:, source:, particulars: { md: @export.text_digest, payload_digest: Approval.digest(payload) }
      approval = Approval.grant(door, payload:, prov:, source:)
      @export.update!(approval:)
      Run.start(RUN, arguments: { export: @export.id, approval: approval.id, digest: self.digest }, prov:, source:)
    end
  end

  # The run's work. One yes is one send: a run under it that nothing confirms may have written, so another is his to approve,
  # with that said (Approval#unsettled_run). One that never reached the agent sent nothing, and goes on, while what he approved
  # (`digest`, the destination and what it says included) is still what would leave: a later run may have written since.
  def deliver(approval, digest)
    return I18n.t("exports.drive.sent") if there?
    raise Run::Failure, I18n.t("exports.drive.unsettled", code: @export.code) if approval.unsettled_run

    refuse_unready
    raise Run::Failure, I18n.t("exports.drive.moved", code: @export.code) if digest != self.digest

    attempt = apart_from_a_restore { Doors::AgentRun.call(DOOR, payload:, approval:, harness: agent) }
    attempt.ok? ? I18n.t("exports.drive.sent") : raise(Run::Failure, attempt.message)
  rescue Brain::Error => refused
    raise Run::Failure, refused.message
  end

  private
    # What the last run found, by its words' key.
    def worries
      [ ((doc.id && !doc.gone? ? :unsure_same : :unsure) if doc.unsure), (:gone if doc.gone?), (:edited if doc.edited?),
        (:damaged if doc.damaged?), (:look if doc.id && !doc.revision),
        (:again if doc.md == @export.text_digest && !there? && !doc.unsure), (:changed if changed?), (:back if doc.holds_newer?(@export)) ].compact
    end

    # A send that would make a new Doc, in a Brain that came back from a copy since it last knew of one (#405): what was sent after the
    # copy is in his folder, with nothing here that says so. And in one made from his Brain 2 (P9-01c), what was sent before the import.
    # The door has no tool to look for it by its name.
    def unknown_docs
      return [] if doc.id && !doc.gone?

      since = [ doc.stood_at, (Goal.find_by(code: @export.subject_code)&.created_at if @export.kind == "goal") ].compact.max
      { restored: Backup::Restore.came_back_from(since:), imported: Brain2::Import.came_since(since) }.compact
        .map { |why, at| Gate::Line.say("exports.drive.warnings.#{why}", at: Gate::Line.ours(at)) }
    end

    def door = DoorSetting.find_by(door: DOOR)
    def agent = @agent ||= Doors::AgentRun.agent

    def content
      text = @export.kept_text("md") || refuse(:drive_file_gone)
      text.force_encoding(Encoding::UTF_8)
    end

    def apart_from_a_restore(&)
      Doors::Apart.hold(LOCK, &)
    rescue Doors::Apart::Held
      refuse(:drive_at_work)
    rescue Original::MoveLock::Restoring
      refuse(:drive_restoring)
    end

    def refuse_unready
      refuse(:drive_not_asked) unless asked?
      refuse(:drive_not_standing) unless stands?
      refuse(:drive_there) if there?
      refuse(:drive_closed) unless self.class.open?
      Doors::AgentRun.refuse_unready(door, Doors::Attempt::DRIVE_DOC)
      refuse(:drive_too_long) unless Doors::AgentRun.fits?(payload)
    end

    def refuse(reason) = raise(Export::Refused.new(reason, field: "drive"))
end
