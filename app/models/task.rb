# Something to do (`TASK-0146`): the owner's own (`mine`), what someone owes him (`waiting`), or what he keeps an eye
# on (`watching`), G-10. Every change is a domain method that records its event (ADR-0001) and has its inverse next to
# it (E-11, D-07). The effective status, blocked, late and age are derived, never input (spec/02 §6).
class Task < ApplicationRecord
  include Codeable, Eventable, Refusable
  include Blockable, Closeable, Droppable, Dueable, Duplicable, Estimable, Involving, Listable, Movable, Notable, OpenableAgain, Parkable, Planned, Proposable, Reopenable

  self.code_prefix = "TASK"

  OPEN_STATUSES = %w[ aberta fazendo aguardando ].freeze
  STATUSES = (OPEN_STATUSES + %w[ fechada descartada ]).freeze
  EDITABLE = %i[ title status priority effort link origin list owner project deliverable ].freeze

  facts :opened, :closed
  acts :opened, as: :fact, undo: ->(event, **provenance) { drop(reason: event.undo_reason, **provenance) }
  acts :updated, as: :fact, opposite: :updated, undo: ->(event, **provenance) { edit(**event.particulars["before"].symbolize_keys, **provenance) }

  belongs_to :owner, class_name: "Person"
  belongs_to :duplicate_of, class_name: "Task", optional: true
  has_many :wins, as: :ref, dependent: :restrict_with_exception

  has_search index: :searchable, async: false, serializer: :search_document

  validates :title, presence: true
  validates :status, inclusion: { in: STATUSES }
  validates :opened_on, presence: true

  scope :active, -> { where(status: OPEN_STATUSES) }

  class << self
    # Brain 2's `action open`. People are given by any name they answer to ("eu" is the owner), blockers by any form
    # of their code. A task too like another is refused with the candidates (G-08), unless the caller judged them
    # different and lists them in `not_duplicate_of`. The task keeps the provenance its opening was recorded with. The due
    # an agent alone or an unattended run gives is its suggestion, whatever it says of it, and needs its `due_reason`.
    def open(title:, owner: nil, list: nil, people: [], blocked_by: [], unblocks: [], due_on: nil, due_suggested: false,
      due_reason: nil, priority: "normal", effort: nil, link: nil, origin: nil, project: nil, deliverable: nil, not_duplicate_of: [],
      prov: nil, source: nil, occurred_on: nil)
      transaction do
        owner = owner.nil? ? Person.owner : Person.resolve(owner)
        due_on = DueDate.parse(due_on)
        raise refusal(:opened, :suggest_agent_only) if due_suggested && !Current.agent_voice?
        due_suggested ||= due_on.present? && Current.agent_voice?
        raise refusal(:opened, :due_reason_required, field: :due_reason) if due_suggested && due_reason.blank?
        raise refusal(:opened, :due_reason_suggests, field: :due_reason) if due_reason.present? && !due_suggested

        people = Array(people).map { Person.resolve(it) }
        project, deliverable = plan_nodes_for(:opened, project, deliverable)
        judged = Array(not_duplicate_of).map { find_task(it) }.uniq
        refuse_dropped_again(title, source)
        # One he closed comes back only from another source: a bill of each month has the same title.
        refuse_again(:opened, where(status: "fechada", source: Original.same_source(source)), title:, by: %w[ task_closed v2_action_closed ]) if source.present?
        refuse_duplicates(Task::Similarity::Profile.new(title:, link:, project: project&.code, deliverable: deliverable&.code,
          people: people.map(&:slug)), judged:)

        task = create!(title:, owner:, list: list_for(owner, list), due_on:, due_suggested:, due_reason:,
          priority:, effort_minutes: Effort.parse(effort), link:, origin:, project:, deliverable:, opened_on: occurred_on || Current.today)
        people.each { task.involvements.create!(person: it) }
        Array(blocked_by).each { task.blocker_links.create!(blocker: find_task(it)) }
        Array(unblocks).each { task.blocked_links.create!(blocked: find_task(it)) }
        judged.each { task.duplicate_pairs.create!(other: it, reason: I18n.t("tasks.duplicates.judged_on_open")) }

        event = task.track_event :opened, prov:, source:, occurred_on:, particulars: {
          after: task.state.merge(task.due_state), people: task.people.map(&:slug), blocked_by: task.blocked_by.map(&:code),
          unblocks: task.unblocks.map(&:code), not_duplicate_of: judged.map(&:code), warnings: task.list_warnings
        }.compact_blank
        task.tap { it.update!(prov: event.prov, source: event.source) }
      end
    end

    def find_task(value)
      value.is_a?(Task) ? value : find_by_code!(value)
    end
  end

  # Brain 2's `action update`: title, status (only the open ones), priority, effort, link, origin, list, owner, project
  # and deliverable. An edit that changes nothing records nothing. Its inverse is the edit back to the `before` it records.
  def edit(prov: nil, source: nil, occurred_on: nil, **changes)
    changes.assert_valid_keys(*EDITABLE)

    transaction do
      before = state
      assign_edit(changes)

      if changed?
        save!
        after = state
        changed = before.keys.reject { before[it] == after[it] }
        track_event :updated, prov:, source:, occurred_on:,
          particulars: { before: before.slice(*changed), after: after.slice(*changed), warnings: list_warnings }.compact_blank
      end
    end
  end

  # `edit` with the due date, the people and the blockers, as the form that edits them all sends it (spec/04, U11): only
  # what is given changes, a key that is absent stays and one that is blank clears (the effort, the project, the due
  # date; an empty list of people or of blockers takes them all off). The due date goes through its own verbs (G-09):
  # firm from the owner, a suggestion with its `due_reason` from an agent alone, so it is one `task_due_set`,
  # `task_due_suggested` or `task_due_cleared` event, or a proposal over a firm one, beside the `task_updated` of the
  # rest; each person and each blocker that comes or goes is its own `task_involved` or `task_blocked` and their
  # inverses (G-10). All in one transaction, and what is already as given records nothing.
  def revise(changes, **provenance)
    changes = changes.to_h.symbolize_keys
    lists = changes.extract!(:due, :due_reason, :people, :blocked)

    transaction do
      edit(**changes, **provenance) if changes.any?
      revise_people(lists[:people], **provenance) if lists.key?(:people)
      revise_blockers(lists[:blocked], **provenance) if lists.key?(:blocked)
      revise_due(lists[:due], reason: lists[:due_reason], **provenance) if lists.key?(:due) || lists[:due_reason].present?
      self
    end
  end

  def open?
    status.in?(OPEN_STATUSES)
  end

  def effective_status
    blocked? ? "bloqueada" : status
  end

  # Days since the last thing that happened to an open task (Brain 2's aging_days).
  def age
    (Current.today - last_activity_on).to_i if open?
  end

  def last_activity_on
    events.maximum(:occurred_on) || opened_on
  end

  # What the events record as before and after.
  def state
    { title:, list:, owner: owner&.slug, status:, priority:, effort: effort_minutes, link:, origin:, project: project&.code,
      deliverable: deliverable&.code }
  end

  # What the owner decided about it, the newest first (Autonomy::OwnerWord).
  def owner_words
    Decisions.new(self).words
  end

  # The importer's own state of the task before and after each Brain 2 event of it ({ event id => [ before, after ] }), which
  # nothing adds to once it is imported.
  def brain2_states
    @brain2_states ||= begin
      imported = events.where(action: Brain2::History::ACTIONS).order(:id).pluck(:id, :particulars).to_h
      imported.keys.zip(Brain2::Fold.action_states(imported.values.pluck("v2")).each_cons(2)).to_h
    end
  end

  # What search finds it by (Brain 2's index.py): the owner's name, how it closed and with what outcome, and its origin.
  def search_document
    { code:, title:, content: [ owner&.name, closure&.how, closure&.outcome, origin ].compact_blank.join("\n") }
  end

  private
    def revise_people(given, **provenance)
      wanted = Array(given).compact_blank.map { Person.resolve(it) }.uniq
      current = people.to_a

      (current - wanted).each { uninvolve(it, **provenance) }
      (wanted - current).each { involve(it, **provenance) }
    end

    def revise_blockers(given, **provenance)
      wanted = Array(given).compact_blank.map { self.class.find_task(it) }.uniq
      current = blocked_by.to_a

      (current - wanted).each { remove_blocker(it, **provenance) }
      (wanted - current).each { add_blocker(it, **provenance) }
    end

    def revise_due(text, reason:, **provenance)
      date = DueDate.parse(text)
      refuse_to(:due_set, :due_reason_suggests, field: :due_reason) if reason.present? && (date.nil? || !Current.agent_voice?)

      if date.nil?
        clear_due(**provenance) unless due_on.nil?
      elsif Current.agent_voice?
        suggest_due(date, reason:, **provenance)
      elsif date != due_on || due_suggested?
        set_due(date, **provenance)
      end
    end

    # Accepting an update records the owner's yes and changes nothing (Proposal::RECORD_ONLY_KINDS), so after one the agent is
    # sent for his words and not to propose again.
    def keep_watching
      accepted = proposals.where(kind: "atualizar-acao", status: "aceita").order(:id).last
      accepted ? refuse_over_owner(:updated, :watching_accepted, proposal: accepted.code) : refuse_over_owner(:updated, :watching_owner_only)
    end

    def assign_edit(changes)
      self.owner, self.list = owner_and_list_after(changes.key?(:owner) ? Person.resolve(changes[:owner]) : nil, changes[:list])
      keep_watching if list_was == "watching" && list != "watching" && Current.agent_voice?
      self.status = settable_status(changes[:status]) if changes.key?(:status)
      self.effort_minutes = Effort.parse(changes[:effort]) if changes.key?(:effort)
      assign_plan(changes)
      assign_attributes(changes.slice(:title, :priority, :link, :origin))
    end

    def settable_status(status)
      refuse_to(:updated, :not_open, status: self.status) unless open?
      refuse_to(:updated, :status_not_settable, field: :status, value: status) unless status.in?(OPEN_STATUSES)
      status
    end

    # Refused while nobody is present (D-10), and for anyone but the owner, in person or relayed.
    def require_owner_voice(verb, key)
      if Current.presence == "unattended"
        raise Brain::Error::ForbiddenPresence, I18n.t("events.refusals.unattended", action: "task_#{verb}")
      elsif !Current.owner_voice?
        refuse_to(verb, key)
      end
    end
end
