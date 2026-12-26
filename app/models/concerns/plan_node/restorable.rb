# Taking a goal or a project back and bringing it back, with nothing lost unsaid (issue 386, ADR-0014 items 13 to 16). A
# removal takes what is inside the node, so its event keeps all of it (`inside`), and its undo puts each record back on its own
# row and under its own code. The undo of an addition takes back only what that addition made: once anything else happened
# inside, or rests on it, it is refused and says what.
module PlanNode::Restorable
  extend ActiveSupport::Concern

  # The most later changes a refusal names: it travels to the page in the flash, a cookie of 4 KB.
  NAMED_MAX = 5
  REMOVALS = %w[ goal_removed project_removed ].freeze

  # An event of a record that left the plan is not undone before what took it out is; and one an older version removed without
  # keeping it does not come back.
  def self.refuse_gone(event, code = event.code)
    named = "code = :code OR EXISTS (SELECT 1 FROM json_each(events.particulars, '$.removed') WHERE value = :code)"
    removals = Event.where(action: REMOVALS).where(named, code:).order(:id).to_a
    standing = Event.standing(removals.map(&:id))
    removal = removals.reverse.find { it.id.in?(standing) }

    removal ? event.refuse_undo_with(:out_of_plan, record: removal.code) : event.refuse_undo_with(:gone, record: code)
  end

  class_methods do
    # The inverse of a removal: the same node again, with what the removal took from inside it, in the removal's one event.
    def put_back(event)
      PlanChange.gate("#{model_name.element}_added")

      transaction do
        node = create_kept({ "id" => event.eventable_id, "code" => event.code, **event.particulars.fetch("before"), **event.particulars["inside"].to_h })
        node.record_structure :added, diff: node.about(:restored).plain, reason: event.undo_reason,
          particulars: { after: node.state.compact, restored: node.inside_codes.presence }
      end
    end

    # Event::Undoable asks it before any inverse runs, and again once nobody else can write.
    def refuse_undo_of(event, ignoring: [])
      node = find_by(id: event.eventable_id)

      if event.action.in?(REMOVALS)
        parent = event.particulars.dig("before", "goal")
        PlanNode::Restorable.refuse_gone(event, parent) if parent && !Goal.exists?(code: parent)
      elsif node.nil?
        # Not when its own removal is undone with it, and first.
        PlanNode::Restorable.refuse_gone(event) if Event.without_record([ event ], ignoring:).any?
      elsif event.action.end_with?("_added")
        node.refuse_unless_as_added(event, ignoring:)
      end
    end

    # The codes the undo of this removal would leave out: an older version named what was inside, and kept none of it.
    def undo_leaves_out(event)
      event.action.in?(REMOVALS) && !event.particulars.key?("inside") ? Array(event.particulars["removed"]) : []
    end
  end

  def inside_codes = subtree_codes - [ code ]

  # The node and what is inside it, as the diff of a change that takes or brings all of it.
  def about(change)
    line = Gate::Line.say("planning.diff.#{change}", code: Gate::Line.id(code), kind: Gate::Line.say("planning.kinds.#{model_name.element}"), title:)
    return line if inside_codes.empty?

    Gate::Line.join([ line, Gate::Line.say("planning.diff.with_inside", count: inside_codes.size, codes: inside_codes.map { Gate::Line.id(it) }) ], "")
  end

  def refuse_unless_as_added(event, ignoring:)
    changes = changes_since(event).where.not(id: ignoring).to_a
    standing = Event.standing(changes.map(&:id))
    changes.select! { it.id.in?(standing) && !made_with?(event, it) }
    uses = events_citing(subtree_codes).where(id: event.id.succ..).to_a

    # Which way out it names depends on what is open: with any history, told by an event or not, Remover is refused too.
    if (later = changes | uses).any?
      later = later.sort_by { -it.id }.uniq { [ it.action, it.code ] }
      event.refuse_undo_with(uses.any? || history? ? :used_inside : :changed_inside, record: code, changes: later.first(NAMED_MAX), more: [ later.size - NAMED_MAX, 0 ].max)
    end
  end

  private
    # What was done to the node, to what is inside it, or to a project that left it, after this event. As in
    # Event.later_changes, the undo of a change that came later still says nothing of its own.
    def changes_since(event)
      projects, deliverables = subtree
      nodes = [ self, *projects, *deliverables ].uniq.group_by { it.class.name }
      own = nodes.map { |type, group| Event.where(eventable_type: type, eventable_id: group.map(&:id)) }.reduce(:or)
      left = Event.where(action: "project_removed").where("json_extract(events.particulars, '$.before.goal') = ?", code)

      own.or(left).where(id: event.id.succ..).where("undoes_event_id IS NULL OR undoes_event_id < ?", event.id)
    end

    # Whether one press made both (Setup::Tree): each line's event names the event of the goal it is under.
    def made_with?(event, other)
      other.particulars["tree"].present? && other.particulars["tree"] == (event.particulars["tree"] || event.id)
    end
end
