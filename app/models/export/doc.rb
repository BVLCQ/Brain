# The one Doc of a kind of export and its record (J-09): what Brain knows of it, read from the runs that wrote it, the oldest
# first. Every export of that kind and record goes to it, whichever is sent, so the link he shared stays.
#
# A run's row stands from before its agent starts (EgressEntry), and its attempt from when it answered, so each run says how
# far it came: nothing here is kept apart from them, and nothing can disagree with them.
class Export::Doc
  # The Doc's id and revision, as the last run that was read back found them; the digest of the export it holds (`md`), or nil
  # when it holds another text, and that export (`export_id`); and the last run, when nothing confirms what it did (`unsure`),
  # with the export it took (`unsure_id`).
  attr_reader :id, :revision, :md, :export_id, :unsure, :unsure_id
  # When a run last read it back.
  attr_reader :stood_at

  def initialize(kind, subject_code)
    @exports = Export.where(kind:, subject_code:)
    runs.each { |run, sent| read(run, sent) }
  end

  # Made here from the id, never the address the agent answered.
  def link = id && "https://docs.google.com/document/d/#{id}/edit"
  # In the trash, or out of reach, when an agent last looked. Its id stays, since he may bring it back, link and all.
  def gone? = @gone == true
  def edited? = @edited == true
  def damaged? = @damaged == true

  # Whether it holds an export newer than this one: the newer was undone, and this one goes back.
  def holds_newer?(export) = md.present? && md != export.text_digest && export_id > export.id

  private
    # Every run of these exports, with the export each one took and its text's digest: his yes says both, by the payload's.
    def runs
      approved = Event.where(eventable_type: "Export", eventable_id: @exports.select(:id), action: "export_drive_approved").order(:id).pluck(:particulars, :eventable_id)
      sent = approved.to_h { |said, export_id| [ said["payload_digest"], { md: said["md"], export_id: } ] }

      sent.any? ? EgressEntry.door_runs.where(door: Export::Drive::DOOR, payload_digest: sent.keys).includes(:attempt).map { [ it, sent[it.payload_digest] ] } : []
    end

    def read(run, sent)
      attempt = run.attempt
      found, reason = attempt&.file_id, attempt&.report&.dig("reason")

      if attempt&.ok?
        stand(found, attempt, **sent)
      elsif reason == "sumiu" && id
        @gone, @md, @unsure = true, nil, nil
      elsif found && reason == "mudou" && attempt.found_text
        same = attempt.found_text == @text
        stand(found, attempt, md: (@md if same), export_id: @export_id, edited: same ? edited? : true, damaged: same && damaged?)
      elsif found && attempt.found_text
        stand(found, attempt, damaged: true)
      else
        # An id with no text beside it is still the Doc's: the next run looks at it, and makes no other.
        stand(found, attempt) if found
        @unsure, @unsure_id = run, sent[:export_id]
      end
    end

    def stand(id, attempt, md: nil, export_id: nil, edited: false, damaged: false)
      @id, @text, @md, @export_id, @stood_at = id, attempt.found_text, md, export_id, attempt.created_at
      @revision = (attempt.report.dig("file", "revision") if @text)
      @gone, @edited, @damaged, @unsure = false, edited, damaged, nil
    end
end
