# Duplicates (G-08; Brain 2's dupes.py and `action open` / `not-dup` / `merge`). Opening a task too like another is
# refused with the candidates; a pair judged different gets a DuplicatePair and leaves the scan; a duplicate merges into
# the task that stays, which takes what only the duplicate had, and the merge undoes.
#
# Merging is the owner's (in person or relayed). An agent merges through `merge_or_propose`: on the decider's yes it
# merges alone, with the verdict on the events and the owner's one-step undo; on its no it is refused with the
# decider's reason; with no decider, or one that is down, it opens an `unificar-acao` proposal for the owner, with the
# reason (G-08, P5-08). An unattended run never merges. Judging a pair different is anyone's, an agent's with its
# provenance.
module Task::Duplicable
  extend ActiveSupport::Concern

  MERGED_FIELDS = %w[ title link ].freeze
  DUE_FIELDS = %w[ due_on due_suggested due_reason ].freeze

  # The decider's verdict on a pair, or nil and why there is none (no decider on, or one that did not decide), with what it
  # was asked about. `asked_nobody` says there was no decider to ask.
  Judgement = Data.define(:verdict, :why, :asked, :asked_nobody) do
    def initialize(asked_nobody: false, **) = super
  end

  included do
    acts :merged, as: :owner_act, decided: true,
      undo: ->(event, **provenance) { Task.find_by_code!(event.particulars["from"]).unmerge(reason: event.undo_reason, **provenance) }
    acts :unmerged, as: :owner_act, undo: ->(event, **provenance) { Task.find_by_code!(event.particulars["from"]).merge(into: self, **provenance) }
    acts :not_duplicate, as: :fact, undo: ->(event, **provenance) { retract_not_duplicate(event.particulars["other"], **provenance) }
    acts :not_duplicate_retracted, as: :fact,
      undo: ->(event, **provenance) { not_duplicate(event.particulars["other"], reason: event.particulars["reason"], **provenance) }

    has_many :duplicate_pairs, dependent: :destroy
    has_many :duplicate_pairs_as_other, class_name: "DuplicatePair", foreign_key: :other_id, inverse_of: :other, dependent: :destroy

    validate :not_a_duplicate_of_itself
  end

  class_methods do
    # The drop a merge made on the duplicate, and the reopening its undo made, each with the event of the pair on the task that
    # stays: that one's Desfazer takes both back, and on its own either would leave the pair half undone. Read from what the
    # events say, so the older ones answer the same: a drop as a duplicate of the task it is merged into then, and a reopening
    # that took back what the pair's own undo did.
    def undone_through(events)
      drops = events.select { it.action == "task_dropped" && it.particulars["duplicate_of"] }
      reopenings = events.select { it.action == "task_reopened" && it.undoes_event_id && it.particulars.dig("before", "duplicate_of") }
      return {} if drops.none? && reopenings.none?

      pairs = Event.where(eventable_type: "Task", action: %w[ task_merged task_unmerged ])
        .where("json_extract(particulars, '$.from') IN (?)", [ *drops, *reopenings ].map(&:code)).order(:id)
        .group_by { [ it.particulars["from"], it.code ] }
      merges = drops.to_h { |drop| [ drop.id, pairs.fetch([ drop.code, drop.particulars["duplicate_of"] ], []).select { it.id < drop.id }.last ] }
      unmerges = reopenings.to_h { |reopening| [ reopening.id, pairs.fetch([ reopening.code, reopening.particulars.dig("before", "duplicate_of") ], []).find { it.undoes_event_id == reopening.undoes_event_id } ] }

      merges.select { |_, pair| pair&.action.to_s == "task_merged" }.merge(unmerges.compact)
    end

    # Tasks like one about to be opened, best first: the open ones and those closed (not dropped) in the last 30 days.
    # The probe is a Task::Similarity::Profile, or its attributes (title, link, people…); `among` are other tasks to look in.
    def similar(probe, threshold: Task::Similarity::CANDIDATE, limit: 5, except: [], among: comparable)
      probe = Task::Similarity::Profile.new(**probe) if probe.is_a?(Hash)
      index = Task::Similarity.new(Task.pluck(:title))

      among.where.not(id: Array(except).map(&:id)).includes(:people, :project, :deliverable).filter_map { |task|
        score, why = index.score(probe, task.similarity_profile)
        { code: task.code, title: task.title, status: task.status, list: task.list, score:, why: } if score >= threshold
      }.sort_by { [ -it[:score], it[:code] ] }.then { limit ? it.first(limit) : it }
    end

    private
      def comparable
        recently_closed = Task.where(status: "fechada").closed_since(Current.today - Task::Similarity::RECENT_CLOSED_DAYS)
        Task.active.or(Task.where(id: recently_closed.select(:id)))
      end

      def refuse_duplicates(probe, judged:)
        if (candidates = similar(probe, threshold: Task::Similarity::STRONG, except: judged)).any?
          raise Brain::Error::DuplicateSuspected.new(I18n.t("tasks.duplicates.suspected", candidates: candidates.map {
            "#{it[:code]} (#{it[:status]}) · #{it[:title]} · #{format("%.2f", it[:score])} · #{it[:why].join("; ")}"
          }.join(" | ")), candidates:)
        end
      end
  end

  def similarity_profile
    Task::Similarity::Profile.new(code:, title:, link:, project: project&.code, deliverable: deliverable&.code, people: people.map(&:slug))
  end

  def merged?
    dropped? && duplicate_of.present?
  end

  # What merging this duplicate into the task that stays would write, written nowhere (Task::Merge), or the refusal: a
  # pair that cannot be merged needs nobody's yes. `deciding` are the codes of the proposals decided by then, the one being
  # accepted first, which it does not settle.
  def merge_plan(into:, title: nil, reason: nil, **act)
    keep = self.class.find_task(into)
    refuse_merge_pair(keep)

    Task::Merge.plan(self, keep, title: title.presence, reason: reason.presence || I18n.t("tasks.duplicates.merged_reason", code: keep.code), **act)
  end

  # This task is the duplicate; `into` stays and takes what `merge_plan` says, worked out in the transaction that writes
  # it: behind the command's gate, the one that compared it with what the owner saw. This one is dropped.
  def merge(into:, title: nil, reason: nil, prov: nil, source: nil, occurred_on: nil)
    require_merge_voice(:merged)
    merge_into(self.class.find_task(into), title:, reason:, prov:, source:, occurred_on:)
  end

  # The way an agent merges (G-08, P5-08): it asks the decider whether this task duplicates `into`. On a yes it merges,
  # and `task_merged` and `task_dropped` keep the verdict; on a no it is refused with the decider's reason and nothing
  # is written; with no decider on, or one down, it opens one `unificar-acao` proposal for the pair (the open one, if
  # there is one already), whose evidence says why the decider did not decide, and returns it. The owner merges at once,
  # with no decider asked; anyone else is refused as `merge` refuses them. The decider judges whether two tasks are one,
  # never what the owner said of them: a merge that would take something of his away is proposed whatever it would say
  # (Task::PairRuling).
  #
  # The decider is never asked inside a transaction (#125, Outbound.request): a caller that holds one asks first, with
  # `judge_duplicate`, and hands the `judgement` in. The pair is checked again in the transaction that writes.
  def merge_or_propose(into:, title: nil, reason: nil, evidence: nil, prov: nil, source: nil, occurred_on: nil, decider: nil, judgement: nil)
    if Current.voice == "agent"
      keep = self.class.find_task(into)
      judgement ||= judge_duplicate(keep, title:, prov:, source:, decider: decider || Memory::Decider.new)
      verdict = judgement.verdict

      transaction do
        [ self, keep ].each(&:reload)
        refuse_merge_pair(keep, title:)
        # Read again: what he said while the decider was thinking counts, a firm date too, which `asked_about` leaves out.
        his = left_to_owner(keep)

        if his || verdict.nil?
          propose_merge(keep, [ evidence.presence, his || judgement.why ].compact.join(" · "), prov:, source:, occurred_on:)
        elsif judgement.asked != asked_about(keep)
          refuse_to(:merged, :judged_before, into: keep.code)
        elsif verdict.yes?
          merge_into(keep, title:, reason:, prov:, source:, occurred_on:, verdict:)
        else
          refuse_to(:merged, :decider_declined, into: keep.code, provider: verdict.provider,
            reason: verdict.reason || I18n.t("tasks.duplicates.decider_no_reason"))
        end
      end
    else
      merge(into:, title:, reason:, prov:, source:, occurred_on:)
    end
  end

  # Asks the decider whether this task duplicates `into`, writing nothing but the call's own rows (EgressEntry,
  # Memory::Usage). What would be refused whatever it answers, a pair that cannot be merged or a call that states no
  # provenance, is refused before anything leaves the machine, and a pair that is the owner's to settle is not asked about.
  def judge_duplicate(into, title: nil, prov: nil, source: nil, decider: Memory::Decider.new)
    keep = self.class.find_task(into)
    refuse_merge_pair(keep, title:)
    refuse_unsourced(:merged, "task_merged", prov, source)
    asked = asked_about(keep)
    his = left_to_owner(keep)

    if his
      Judgement.new(verdict: nil, why: his, asked:)
    elsif decider.available?
      Judgement.new(verdict: decider.same_task?(self, keep), why: nil, asked:)
    else
      Judgement.new(verdict: nil, why: I18n.t("memory.decider.none"), asked:, asked_nobody: true)
    end
  rescue Memory::Decider::Unavailable => error
    Judgement.new(verdict: nil, why: error.message, asked:)
  end

  # Undoes the merge into the task this one is a duplicate of, and reopens this one. What was edited since the merge
  # stays as it was edited: a field comes back only while it still holds what the merge wrote.
  def unmerge(reason: nil, prov: nil, source: nil, occurred_on: nil)
    require_merge_voice(:unmerged)
    keep = duplicate_of
    merging = keep && keep.events.where(action: "task_merged").order(id: :desc).find { it.particulars["from"] == code }
    refuse_to(:unmerged, :not_merged) unless merged? && merging
    dropped = events.where(action: "task_dropped", id: merging.id..).order(:id).first
    merging = merging.particulars

    transaction do
      restored, kept = restore_fields(keep, merging)
      restore_people(keep, merging["people"])
      restore_blocks(keep, merging)
      keep.notes.where(body: merging["note"]).order(:id).last&.destroy!

      keep.track_event :unmerged, prov:, source:, occurred_on:, particulars: { from: code, restored:, kept: }.compact_blank
      reopen reason: reason.presence || I18n.t("tasks.duplicates.unmerged_reason", code: keep.code),
        as: status_before(dropped), prov:, source:, occurred_on:
    end
  end

  # Brain 2's `action not-dup`: this task and `other` were judged different, for a reason, and the pair leaves the scan.
  def not_duplicate(other, reason:, prov: nil, source: nil, occurred_on: nil)
    other = self.class.find_task(other)
    refuse_to(:not_duplicate, :reason_required, field: :reason) if reason.blank?
    refuse_to(:not_duplicate, :judge_pair) if other == self
    refuse_to(:not_duplicate, :already_judged, other: other.code) if duplicate_pairs.exists?(other:)
    refuse_over_owner(:not_duplicate, :judged_together, other: other.code) if Current.agent_voice? && Task::PairRuling.new(self, other).together?

    transaction do
      duplicate_pairs.create!(other:, reason:)
      notes.create!(body: I18n.t("tasks.notes.not_duplicate", code: other.code, reason:), author: Current.actor_kind)
      track_event :not_duplicate, particulars: { other: other.code, reason: }, prov:, source:, occurred_on:
    end
  end

  # The pair goes back to the scan, and the judgement's note goes with it.
  def retract_not_duplicate(other, prov: nil, source: nil, occurred_on: nil)
    other = self.class.find_task(other)
    pair = duplicate_pairs.find_by(other:) || refuse_to(:not_duplicate_retracted, :not_judged, other: other.code)
    refuse_over_owner(:not_duplicate_retracted, :judged_different, other: other.code) if Current.agent_voice? && Task::PairRuling.new(self, other).judged_different?

    transaction do
      pair.destroy!
      notes.where(body: I18n.t("tasks.notes.not_duplicate", code: other.code, reason: pair.reason)).order(:id).last&.destroy!
      track_event :not_duplicate_retracted, particulars: { other: other.code, reason: pair.reason }, prov:, source:, occurred_on:
    end
  end

  # The fields a merge may change, as its event records them.
  def merge_state
    { title:, link: }.merge(due_state).as_json
  end

  private
    def merge_into(keep, title:, reason:, prov:, source:, occurred_on:, verdict: nil)
      transaction do
        plan = merge_plan(into: keep, title:, reason:)
        keep.update!(plan.changes)
        plan.joining.each { |slug| keep.involvements.create!(person: Person.find_by!(slug:)) }
        move_blocks(keep, plan)
        note = I18n.t("tasks.notes.merged", code:, title: self.title)
        keep.notes.create!(body: note, author: Current.actor_kind)

        keep.track_event :merged, prov:, source:, occurred_on:, verdict:, particulars: {
          from: code, before: plan.before, after: plan.after, people: plan.joining, links_added: plan.links_added, links_removed: plan.links_removed, note:
        }
        drop reason: plan.reason, duplicate_of: keep, prov:, source:, occurred_on:, verdict:
      end
    end

    def refuse_merge_pair(keep, title: nil)
      refuse_to(:merged, :merge_pair) if keep == self
      refuse_to(:merged, :merge_open, into: keep.code) unless open? && keep.open?
      refuse_over_owner(:merged, :kept_apart, into: keep.code) if Current.agent_voice? && Task::PairRuling.new(self, keep).apart?
      refuse_over_owner(:merged, :title_his, into: keep.code) if Current.agent_voice? && Task::PairRuling.new(self, keep).title_his?(title)
    end

    # Asked before the decider, so nothing leaves the machine for a pair that is his to settle, and again as it is written.
    def left_to_owner(keep)
      Task::PairRuling.new(self, keep).left_to_owner
    end

    # What the decider judges a pair by (Memory::Decider): a verdict is about these words and no others.
    def asked_about(keep)
      [ self, keep ].map { |task| [ task.code, task.title, task.people.map(&:slug).sort ] }
    end

    # One open duplicate proposal per pair: the one already open stands.
    def propose_merge(keep, evidence, prov:, source:, occurred_on:)
      Proposal.pending.find_by(kind: Proposal::DUPLICATE_KINDS, target: [ self, keep ], into: [ self, keep ]) ||
        Proposal.propose(kind: "unificar-acao", summary: I18n.t("tasks.duplicates.merge_proposed", code:, into: keep.code),
          target: self, into: keep, evidence: evidence.presence, prov:, source:, occurred_on:)
    end

    # Merging needs the owner's voice; an agent alone, or nobody, is sent to the gate. An agent merges through
    # `merge_or_propose`, on the decider's yes (G-08).
    def require_merge_voice(verb)
      unless Current.owner_voice?
        raise Brain::Error::GateRequired, I18n.t("tasks.refusals.merge_owner_only", action: "task_#{verb}")
      end
    end

    # The blocks the plan takes away and adds, and the system's note on each open task whose blocker changed.
    def move_blocks(keep, plan)
      tasks = Task.where(code: [ *plan.links_added, *plan.links_removed ].flatten).index_by(&:code)

      plan.links_removed.each { |blocker, blocked| TaskBlock.find_by!(blocker: tasks[blocker], blocked: tasks[blocked]).destroy! }
      plan.links_added.each { |blocker, blocked| TaskBlock.create!(blocker: tasks[blocker], blocked: tasks[blocked]) }
      plan.moved.each { tasks[it].note_block_moved(from: self, to: keep) }
    end

    def restore_fields(keep, merging)
      before, after = merging["before"], merging["after"]
      groups = (MERGED_FIELDS.map { [ it ] } + [ DUE_FIELDS ]).reject { |fields| before.slice(*fields) == after.slice(*fields) }
      restored, kept = groups.partition { |fields| keep.merge_state.slice(*fields) == after.slice(*fields) }

      keep.update!(restored.flatten.index_with { before[it] })
      [ restored.flatten, kept.flatten ]
    end

    def restore_people(keep, slugs)
      keep.involvements.joins(:person).where(people: { slug: slugs }).each(&:destroy!)
    end

    def restore_blocks(keep, merging)
      merging["links_added"].each do |blocker, blocked|
        TaskBlock.find_by(blocker: Task.find_by(code: blocker), blocked: Task.find_by(code: blocked))&.destroy!
      end

      merging["links_removed"].each do |blocker, blocked|
        blocker, blocked = Task.find_by!(code: blocker), Task.find_by!(code: blocked)

        unless TaskBlock.exists?(blocker:, blocked:)
          TaskBlock.create!(blocker:, blocked:)
          blocked.note_block_moved_back(from: keep, to: self) if blocker == self && blocked != keep && blocked.open?
        end
      end
    end

    def not_a_duplicate_of_itself
      errors.add(:duplicate_of, :itself) if duplicate_of_id && duplicate_of_id == id
    end
end
