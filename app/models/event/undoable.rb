# Undo (E-11, D-07; ADR-0001 §5): an event is undone by the inverse its model declared (Eventable.acts). The inverse
# records its own events, each pointing back with `undoes_event_id`, so "undone" is derived and never stored. It
# answers to the autonomy policy like any change, for whoever undoes: the owner undoes an agent's close with one click
# (D-03), and an agent alone cannot reopen what it closed. Undo is not a class of its own: the inverse's class decides.
#
# An event is undone while some undo of it still stands, and an undo is itself undone (a redo) by the same means, so
# the history reads both ways. And an event whose record changed after it is not undone: the inverse would write over
# the newer change. That is `superseded?`, the stack rule: only what the record last did, and still holds, is undone;
# undoing the later change first opens the earlier one. A later undo that takes back something older than the event
# also changed the record after it, so it counts like any change: whatever the chain, an undo applies only to the newest
# standing state, and the history never says a change stands that the record does not hold. What that later undo took back
# with it stands in no one's way: the drop a merge made is over once the merge is undone, though no undo names it.
#
# An approval already spent is not undone either (#374, Approval.spent): its inverse only withdraws it, which brings nothing
# of the act back, so it says why, like an irreversible event, and the act's own event is the one that may be undone.
#
# Nor is an event that another record's act made as a part of itself (`undone_through`, asked of the model: the drop of a
# duplicate, which its merge made): it comes back with that act, and on its own would leave the act half undone.
module Event::Undoable
  extend ActiveSupport::Concern

  # A refusal that says why, so a face can word it for the owner (the toast has no action code in it, L-07) while the JSON
  # face keeps the message with the action in it (F-06).
  class Refused < Brain::Error::Validation
    # `record` is the code of the record the words name; `changes` are the events that stand in the way, the first few of
    # them, and `more` is how many it leaves out.
    attr_reader :key, :why, :record, :changes, :more

    def initialize(key, message, why: nil, record: nil, changes: [], more: 0, **details)
      @key, @why, @record, @changes, @more = key, why, record, changes, more
      super(message, **details)
    end
  end

  # An undo that put files of the owner's back and then failed. Its rows are rolled back and the files are not, so it says
  # which are in their place and which are not, as each prepared undo tells it (`report`), and asking again ends it.
  class Halfway < Refused
    attr_reader :returned, :left

    def initialize(prepared)
      returned, left = prepared.partition(&:returned?)
      @returned, @left = returned.map(&:report), left.map(&:report)
      key = @left.any? ? :halfway : :halfway_all

      super(key, I18n.t(key, scope: "events.undo.refusals", returned: codes(@returned), left: codes(@left)))
    end

    private
      def codes(reports) = reports.pluck("code").sort.to_sentence
  end

  included do
    has_many :undone_by, class_name: "Event", foreign_key: :undoes_event_id, inverse_of: :undoes_event
  end

  # The most events one change takes back together: no more than a request could record in one change (review pitfall 3).
  TOGETHER_MAX = 50

  class_methods do
    # Undoes these events as one change, the newest first, all or none: what one request recorded comes back whole.
    # What an inverse has to do before it (#prepare_undo) runs outside the transaction, so SQLite's one write lock never
    # waits on a big file.
    #
    # An inverse may write outside the database, where no rollback reaches, so every event is asked whether it can be
    # undone before any inverse runs: first before a file is prepared, and again once nobody else can write a row.
    def undo_together(events, reason: nil, **provenance)
      # The oldest first, whoever asks, so of two undos of the same events one always gets through.
      events = events.sort_by(&:id)
      refuse_together(events)
      events.each(&:prepare_undo)
      transaction do
        # Past what this request had read of them (review pitfall 102).
        uncached { refuse_together(events) }
        events.reverse.flat_map { it.undo(reason:, **provenance) }
      end
    rescue StandardError => error
      prepared = events.filter_map(&:prepared_undo)
      raise unless prepared.any?(&:placed?)

      Rails.logger.error("An undo stopped halfway (#{AfterCommit.causes(error).join(", ")})")
      raise Halfway.new(prepared)
    ensure
      events.each(&:discard_prepared_undo)
    end

    # Whether the change holds: no undo of it stands. An undo stands unless it was undone itself, so the answer follows
    # the chain to its end.
    def standing?(id)
      standing(id).any?
    end

    # Of these events, those whose change holds, answered from one walk down the chains of their undos.
    def standing(*ids)
      ids = ids.flatten
      _, holds = undo_chains(ids)
      ids.select(&holds)
    end

    # What each of these events offers ({ id => #undo_state }), answered for all of them at once: one walk down the chains
    # of their undos and one read of what came after them, however many there are (the drawer's 300 entries).
    def undo_states(events, ignoring: [])
      acts = events.to_h { [ it.id, it.declared_act ] }
      spent = spent_approvals(events).to_set
      parts = undone_through(events)
      open = events.select { acts[it.id]&.undo && !acts[it.id].irreversible && !spent.include?(it) && !parts.key?(it.id) }
      later = later_changes(open, ignoring:)
      undoers, holds = undo_chains([ *open.map(&:id), *later.values.flatten(1).map(&:first) ])
      free = open.reject { |event| (undoers[event.id].any? && !holds.(event.id)) || still_over(event, later[event.id], holds).any? }
      free -= without_record(free, ignoring:)
      undoable = (free - held_up(free, ignoring:)).to_set
      elsewhere = undone_elsewhere(events)

      events.to_h do |event|
        act = acts[event.id]
        state =
          if elsewhere.key?(event.id)
            elsewhere[event.id]
          elsif act&.irreversible || spent.include?(event)
            :irreversible
          elsif Current.from_a_phone? && !event.from_a_phone?
            nil
          elsif act&.undo && !parts.key?(event.id)
            if undoers[event.id].any? && !holds.(event.id) then :undone elsif undoable.include?(event) then :undoable end
          end
        [ event.id, state ]
      end
    end

    # Of these events, what is offered of those whose undo is an act of its own, which another page has (`elsewhere:`, Eventable.acts):
    # `:elsewhere` where that act may be asked for, `:undone` once it was, and `:told` where only that page can say.
    def undone_elsewhere(events)
      events.group_by(&:declared_act).select { |act, _| act&.elsewhere }.reduce({}) { |states, (act, group)| states.merge(act.elsewhere.call(group)) }
    end

    # Of these events, those whose record is gone and whose inverse would act on it (issue 391): only a removal's puts one back.
    # One read per type. A removal among `ignoring` is undone first, so what came before it finds the record there.
    def without_record(events, ignoring: [])
      removals = ignoring.any? ? where(id: ignoring).select { it.declared_act&.brings_back } : []
      brought_back = ->(event) { removals.any? { |removal| removal.id > event.id && [ removal.eventable_type, removal.eventable_id ] == [ event.eventable_type, event.eventable_id ] } }
      acting = events.select { |event| event.eventable_id && !event.declared_act&.brings_back && !brought_back.(event) }
      here = acting.group_by(&:eventable_type).to_h { |type, group| [ type, type.constantize.where(id: group.map(&:eventable_id)).ids.to_set ] }
      acting.reject { here[it.eventable_type].include?(it.eventable_id) }
    end

    # Of these events, those another record stands in the way of, as their model finds it (`undo_held_up`: a merge whose duplicate he
    # reopened since). The refusal says which changes to take back first (`refuse_undo_of`).
    def held_up(events, ignoring: [])
      events.group_by(&:eventable_type).flat_map { |type, group| type&.safe_constantize.try(:undo_held_up, group, ignoring:).to_a }
    end

    # Of these events, those that are a part of another record's act, with the event of that act ({ id => event }).
    def undone_through(events)
      events.group_by(&:eventable_type).map { |type, group| type&.safe_constantize.try(:undone_through, group).to_h }.reduce({}, :merge)
    end

    # Of these events, those that gave an approval that is spent by now (Approval.spent), in one read.
    def spent_approvals(events)
      grants = events.select { it.eventable_type == "Approval" && it.action.approval_granted? }
      spent = grants.any? ? Approval.spent.where(id: grants.map(&:eventable_id)).ids.to_set : Set.new
      grants.select { spent.include?(it.eventable_id) }
    end

    # What the record of each of these events did after it that still holds and writes over it ({ id => [ ids ] }).
    def standing_after(events, ignoring: [])
      later = later_changes(events, ignoring:)
      _, holds = undo_chains(later.values.flatten(1).map(&:first))
      events.to_h { [ it.id, still_over(it, later[it.id], holds) ] }
    end

    # What each of these events' records did after it, standing or not, the newest first, each with the event it undoes, if it is an
    # undo ({ id => [ [ id, undoes ] ] }): the later changes of the same record (of an event of an area with no record, a Saúde fix,
    # the events of its own action). Which of them write over it is for `still_over` to say.
    #
    # A change on the record's other side (`beside:`, Eventable.acts) writes over nothing of this one's, nor does an event that stands
    # alone (`apart:`), over which nothing is written either.
    #
    # `ignoring` are events that go with these (what one request recorded, undone together): they are never listed, nor is a part of
    # one of them.
    def later_changes(events, ignoring: [])
      with_record, without = events.partition(&:eventable_id)
      scopes = with_record.group_by(&:eventable_type).map { |type, group| where(eventable_type: type, eventable_id: group.map(&:eventable_id), id: (group.map(&:id).min + 1)..) }
      scopes += without.group_by { [ it.eventable_type, it.action ] }.map { |(type, action), group| where(eventable_type: type, eventable_id: nil, action:, id: (group.map(&:id).min + 1)..) }
      rows = scopes.any? ? scopes.reduce(:or).where.not(id: ignoring).pluck(:eventable_type, :eventable_id, :action, :id, :undoes_event_id) : []
      parts = parts_of(ignoring, rows)
      after = rows.reject { |*, id, _| parts.include?(id) }.group_by { |type, record, action| [ type, record, (action unless record) ] }

      beside, apart = %i[ beside_actions apart_actions ].map { |side| events.map(&:eventable_type).uniq.index_with { |type| type.safe_constantize.try(side).to_a } }

      events.to_h do |event|
        candidates = after.fetch([ event.eventable_type, event.eventable_id, (event.action unless event.eventable_id) ], [])
        aside, alone = beside[event.eventable_type], apart[event.eventable_type]
        candidates = alone.include?(event.action) ? [] : candidates.reject { |_, _, action,| alone.include?(action) } if alone.any?
        candidates = candidates.select { |_, _, action,| aside.include?(action) == aside.include?(event.action) } if aside.any?
        [ event.id, candidates.filter_map { |*, id, undoes| [ id, undoes ] if id > event.id }.sort_by { |id, _| -id } ]
      end
    end

    # What the owner did, an agent alone or an unattended run never undoes, his undo of something included (a redo): his
    # ruling of 2026-12-22 (D-11), for every record and every inverse. All of the events or none, saying which are his. The
    # undo of a consent of his that only withdraws it stays open to anyone (`withdraws:`, Eventable.acts).
    def keep_what_the_owner_did(events)
      his = Current.agent_voice? ? events.select { it.by_owner? && !it.declared_act&.withdraws } : []

      if his.any?
        what = his.map { I18n.t(it.code ? :owner_event : :owner_event_alone, scope: "events.undo.refusals", code: it.code, event: it.id) }.to_sentence
        Autonomy::Policy.refuse_over_owner(I18n.t("events.undo.refusals.owner_only", action: his.first.action, what:), review_code: his.first.code)
      end
    end

    # From his phone he takes back what he did from one, and nothing else (N-14, Q-144): an event keeps the phone it was done from, so one
    # with none is of an act that no phone was asked about, whatever its verb.
    def keep_to_what_a_phone_did(events)
      raise Brain::Error::ForbiddenPresence, I18n.t("autonomy.refusals.phone") if Current.from_a_phone? && !events.all?(&:from_a_phone?)
    end

    private
      # Of what the record did after this event, what writes over it: a change, or an undo of something older than it, which takes the
      # record back past it. An undo of the event itself is its undo, and one of a later change counts through whether that change holds.
      #
      # An undo takes the record back past everything between what it undoes and itself, so none of that writes over anything while the
      # undo is in force: it holds, and no newer undo in force took the record back past it in turn. Nothing names the reopening a
      # merge's undo leaves on the duplicate, so when the merge is made again, the drop recorded there is what tells it is over (P3-16d).
      # Read the newest first, how far back the undos in force reach is all there is to know.
      def still_over(event, later, holds)
        reach = nil

        later.filter_map do |id, undoes|
          next if (reach && reach < id) || !holds.(id)

          reach = [ reach, undoes ].compact.min if undoes
          id if undoes.nil? || undoes < event.id
        end
      end

      def refuse_together(events)
        events.reverse_each { it.refuse_undo(ignoring: events.map(&:id)) }
        keep_what_the_owner_did(events)
        keep_to_what_a_phone_did(events)
      end

      # The undos of these events down every chain ({ id => [ ids of its undos ] }), and whether an event holds: no undo
      # of it holds.
      #
      # An undo may write on other records too (the duplicate it opens again, a note on a task it blocks again), and its own undo leaves
      # those in the history: what was written on the event's own record says whether the undo stands, where there is any.
      def undo_chains(ids)
        fields = %i[ id eventable_type eventable_id ]
        undoers, records = {}, {}
        frontier = where(id: ids).pluck(*fields)

        while frontier.any?
          frontier.each { |id, *record| records[id] = record }
          rows = where(undoes_event_id: frontier.map(&:first)).pluck(:undoes_event_id, *fields)
          rows.group_by(&:first).each { |target, group| undoers[target] = (group.select { |_, _, *record| record == records[target] }.presence || group).map(&:second) }
          frontier = rows.map { it.drop(1) }
        end

        undoers.default = []
        holds = {}
        holds_up = ->(event_id) { holds.fetch(event_id) { holds[event_id] = undoers[event_id].none?(&holds_up) } }
        [ undoers, holds_up ]
      end

      # Of these rows (Event.later_changes), the ids of those that are a part of one of these acts.
      def parts_of(acts, rows)
        parts = acts.any? ? rows.filter_map { |type, _, action, id,| id if type.safe_constantize.try(:part_actions).to_a.include?(action) } : []
        parts.any? ? undone_through(where(id: parts).to_a).select { |_, whole| acts.include?(whole.id) }.keys : []
      end
  end

  # Runs the inverse on the record as it stands now (on its class, when it is the one that brings the record back or the event
  # names none, as a Saúde fix's does), with this event and the undoer's provenance, and returns the events this call
  # recorded. The check and the write are one transaction, so nothing comes between them.
  def undo(reason: nil, **provenance)
    @undo_reason = reason

    transaction do
      refuse_undo
      Event.keep_what_the_owner_did([ self ])
      Event.keep_to_what_a_phone_did([ self ])
      act = declared_act
      earlier = Event.where(undoes_event_id: id).ids

      Current.set(undoing: self) { ((reload_eventable if eventable_id) || eventable_type.constantize).instance_exec(self, **provenance, &act.undo) }
      Event.where(undoes_event_id: id).where.not(id: earlier).order(:id).to_a
    end
  end

  # What the record prepared for the undo of this event, if it had anything to: an object its inverse uses, that says
  # what it did outside the database (`placed?`, `returned?`, `report`), and that is discarded once the undo ended, used
  # or not. Nothing is prepared for an undo that would be refused.
  attr_reader :prepared_undo

  def prepare_undo
    @prepared_undo = (eventable.prepare_undo(self) if eventable_id && eventable.respond_to?(:prepare_undo))
  end

  def discard_prepared_undo
    @prepared_undo&.discard
    @prepared_undo = nil
  end

  # The reason an inverse that asks for one (reopen, drop, reinstate…) records.
  def undo_reason
    @undo_reason.presence || I18n.t("events.undo.reason")
  end

  # Some undo of it still stands (an undone undo brings it back).
  def undone?
    undone_by.exists? && !Event.standing?(id)
  end

  # The record changed after this, and that change still holds (`still_over` says what counts as one).
  #
  # `ignoring` are events that go with this one (what one request recorded, undone together): they do not count.
  def superseded?(ignoring: [])
    Event.standing_after([ self ], ignoring:).fetch(id).any?
  end

  # What the drawer offers on the event: `:undoable` (Desfazer), `:undone`, `:irreversible` (with its reason; a spent
  # approval too), `:elsewhere` or `:told` (Event.undone_elsewhere), or nil for one with nothing to say: no inverse, or a record that changed since or is gone. Event.undo_states
  # answers it for many at once.
  def undo_state(ignoring: [])
    Event.undo_states([ self ], ignoring:).fetch(id)
  end

  # Whether #undo would go ahead as far as the event itself goes: it has an inverse, and nothing undid it or came after
  # it. Whoever undoes it still answers to the owner's word (Event.keep_what_the_owner_did) and to the inverse's policy.
  def undoable?(ignoring: [])
    undo_state(ignoring:) == :undoable
  end

  # Whether its model declared an inverse for the verb.
  def undo_declared?
    declared_act&.undo.present?
  end

  # Why #undo refuses, as a key of `events.undo.refusals`, or nil when it would not refuse. `ignoring` are events that go
  # with this one and are undone before it: what they did to it does not count.
  def undo_refusal(ignoring: [])
    act = declared_act

    if act&.irreversible || spent_approval?
      :irreversible
    elsif act&.undo.nil?
      :not_undoable
    elsif undone? && undone_by.where(id: ignoring).none?
      :already_undone
    elsif Event.undone_through([ self ]).any?
      :part_of_merge
    elsif superseded?(ignoring:)
      :superseded
    elsif Event.without_record([ self ], ignoring:).any?
      :record_gone
    end
  end

  # Whether it gave an approval that is spent by now.
  def spent_approval?
    Event.spent_approvals([ self ]).any?
  end

  # The words of an irreversible event's reason, from the locale (the declaration's own is the developer's). Asked only of
  # an event already judged irreversible: a granted approval is one once it is spent.
  def irreversible_reason
    if (reason = declared_act&.irreversible)
      I18n.t(action, scope: "events.undo.irreversible", default: reason)
    elsif action.approval_granted?
      I18n.t("events.undo.approval_spent")
    end
  end

  # What its model declared for the verb: the inverse, or why it is irreversible; nil when none did.
  def declared_act
    eventable_type&.safe_constantize.try(:act_of, action)
  end

  # The codes its undo would leave out, which the drawer says before he presses it: none, but where its model says so.
  def undo_leaves_out
    eventable_type&.safe_constantize.try(:undo_leaves_out, self).to_a
  end

  # An inverse's own refusal, worded as the ones here are.
  def refuse_undo_with(key, record: code, changes: [], more: 0, **interpolations)
    said = changes.map { I18n.t("events.undo.refusals.change", code: it.code, action: it.action, event: it.id) }
    said << I18n.t("events.undo.refusals.more", count: more) if more.positive?
    message = I18n.t(key, scope: "events.undo.refusals", action:, code: record, changes: said.join(", "), **interpolations)
    raise Refused.new(key, message, why: interpolations[:why], record:, changes:, more:)
  end

  # A model may judge more than its own record, and name what it found (`refuse_undo_of`: a goal, by what is inside it).
  def refuse_undo(ignoring: [])
    key = undo_refusal(ignoring:)
    eventable_type&.safe_constantize.try(:refuse_undo_of, self, ignoring:) if key.in?([ nil, :superseded, :record_gone ])

    if key
      key = :processed_since if key == :superseded && eventable.try(:processed_since?, self)
      refuse_undo_with key, changes: Event.undone_through([ self ]).values, why: (irreversible_reason if key == :irreversible)
    end
  end
end
