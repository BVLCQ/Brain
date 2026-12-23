# The owner's last word on a title (D-11, #70), the one place that answers it. He ended a record (dropped, discarded, retired):
# the same title, however it is written, does not come back from an agent alone or an unattended run, be it a new record, a
# rename, an edit, a merge's title or an undo (Eventable#track_event asks for every event that gives a title). A type declares
# it (`ends_titles`), with the actions that end a record and those that bring one back, Brain 2's included.
#
# What he said last stands, over every record with that title: he ended one, he opened or brought back one, or he accepted the
# proposal to bring it back. Only the title counts, never the source: one task dropped would silence its whole meeting.
class Autonomy::TitleWord
  Ending = Data.define(:status, :ends, :backs)

  # The title an event gives its record, when it is another one than it had.
  def self.given(verb, particulars)
    was, now = particulars.as_json.values_at("before", "after").map { it.is_a?(Hash) ? it["title"] : (it if verb.to_s == "renamed") }
    now if now.present? && !Folding.same_words?(was.to_s, now)
  end

  def initialize(model, title, ending: model.title_ending, among: model.all)
    @model, @title, @ending, @among = model, title, ending, among
  end

  # The event of his that ended a record under this title, when nothing he said since brings it back; or nil.
  def event
    return @event if defined?(@event)

    last = ended.filter_map { it.ended_by_owner(@ending) }.max_by(&:id)
    @event = (last unless last.nil? || brought_back_since?(last) || agreed_since?(last))
  end

  def record = ended.find { it.id == event.eventable_id }

  # What an agent asks him, word for word, so that his yes is to this and to nothing else.
  def sentence(of = record)
    I18n.t("events.title_ended.sentence", code: of.code, title: @title)
  end

  private
    def ended
      @ended ||= same_title(@among.where(status: @ending.status)).select { it.ends_title?(@ending) }
    end

    def brought_back_since?(last)
      ids = same_title(@model.all).map(&:id)
      Event.where(eventable_type: @model.polymorphic_name, eventable_id: ids, action: @ending.backs, id: last.id.succ..).any?(&:by_owner?)
    end

    # His yes counts for every record he ended under the title, whichever of them the proposal names.
    def agreed_since?(last)
      Proposal.agreement(*ended.map { sentence(it) })&.id.to_i > last.id
    end

    def same_title(records)
      records.where(id: records.pluck(:id, :title).filter_map { |id, title| id if Folding.same_words?(title, @title) }).to_a
    end
end
