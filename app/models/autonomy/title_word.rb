# The owner's last word on a title (D-11, #70), the one place that answers it. He ended a record (dropped, discarded, retired):
# the same title, however it is written, does not come back from an agent alone or an unattended run, be it a new record, a
# rename, an edit, a merge's title or an undo (Eventable#track_event asks for every event that gives a title). A type declares
# it (`ends_titles`), with the actions that end a record and those that bring one back, Brain 2's included.
#
# What he said last stands, over every record with that title: he ended one, he opened or brought back one, or he accepted the
# proposal to bring it back, which the next record to take the title uses up. Only the title counts, never the source: one task
# dropped would silence its whole meeting. And a title in use when he ended one of its records, or since, is not ended: he took
# away one of two (`title_lives?`).
class Autonomy::TitleWord
  # `ended` is the scope of the records that ended, `title` the field that names one.
  Ending = Data.define(:ended, :ends, :backs, :title) do
    def ended?(record) = record.class.where(id: record.id).merge(record.class.instance_exec(&ended)).exists?
  end

  # The title an event gives its record, when it is another one than it had.
  def self.given(verb, particulars, field = :title)
    was, now = particulars.as_json.values_at("before", "after").map { it.is_a?(Hash) ? it[field.to_s] : (it if verb.to_s == "renamed") }
    now if now.present? && !Folding.same_words?(was.to_s, now)
  end

  # `among` are the records that share a list of titles (a project's deliverables); `gone` those that ended by leaving their
  # table, as his events keep them (Win).
  def initialize(model, title, ending: model.title_ending, among: model.all, within: among, gone: [])
    @model, @title, @ending, @among, @within, @gone = model, title, ending, among, within, gone
  end

  # The event of his that ended a record under this title, when nothing he said since brings it back; or nil.
  def event
    return @event if defined?(@event)

    last = ended.filter_map { it.ended_by_owner(@ending) }.max_by(&:id)
    @event = (last unless last.nil? || lives?(last) || brought_back_since?(last) || agreed_since?(last))
  end

  def record = ended.find { it.id == event.eventable_id }

  # What an agent asks him, word for word, so that his yes is to this and to nothing else.
  def sentence(of = record)
    I18n.t("events.title_ended.sentence", code: of.code, title: @title)
  end

  # The code a text that is that sentence names, or nil.
  def self.asked(text)
    pattern = Regexp.escape(I18n.t("events.title_ended.sentence", code: "CODE", title: "TITLE")).sub("CODE", '(\\S+)').sub("TITLE", ".+")
    text.to_s[/\A#{pattern}\z/m, 1]
  end

  private
    def ended
      @ended ||= [ *same_title(@among.instance_exec(&@ending.ended)).select { it.ends_title?(@ending) }, *@gone.select { Folding.same_words?(it.title, @title) } ]
    end

    def lives?(last)
      same_title(@within.where.not(id: @within.instance_exec(&@ending.ended))).any? { it.title_lives?(last) }
    end

    def brought_back_since?(last)
      ids = [ *same_title(@within).map(&:id), *@gone.map(&:id) ]
      Event.where(eventable_type: @model.polymorphic_name, eventable_id: ids, action: @ending.backs, id: last.id.succ..).any?(&:by_owner?)
    end

    # His yes counts for every record he ended under the title, whichever of them the proposal names, and for one record more.
    def agreed_since?(last)
      yes = Proposal.agreement(*ended.map { sentence(it) })
      yes.present? && yes.id > last.id && !given_since?(yes)
    end

    def given_since?(yes)
      Event.where(eventable_type: @model.polymorphic_name, id: yes.id.succ..).any? do |event|
        title = self.class.given(event.action.delete_prefix("#{@model.event_prefix}_"), event.particulars, @ending.title)
        title && Folding.same_words?(title, @title)
      end
    end

    def same_title(records)
      records.where(id: records.pluck(:id, @ending.title).filter_map { |id, title| id if Folding.same_words?(title, @title) }).to_a
    end
end
