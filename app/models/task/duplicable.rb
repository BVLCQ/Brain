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
    # Tasks like one about to be opened, best first: the open ones and those closed (not dropped) in the last 30 days.
    # The probe is a Task::Similarity::Profile, or its attributes (title, link, people…).
    def similar(probe, threshold: Task::Similarity::CANDIDATE, limit: 5, except: [])
      probe = Task::Similarity::Profile.new(**probe) if probe.is_a?(Hash)
      index = Task::Similarity.new(Task.pluck(:title))

      comparable.where.not(id: Array(except).map(&:id)).includes(:people, :project, :deliverable).filter_map { |task|
        score, why = index.score(probe, task.similarity_profile)
        { code: task.code, title: task.title, status: task.status, list: task.list, score:, why: } if score >= threshold
      }.sort_by { [ -it[:score], it[:code] ] }.first(limit)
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

  # This task is the duplicate; `into` stays. It takes a new title if given, this one's people (and its owner, when
  # another), its link when it has none, its firm due when that is earlier or its own is missing or only suggested, and
  # its blockers both ways; the open tasks this one blocked are blocked by `into` instead. This one is dropped.
  def merge(into:, title: nil, reason: nil, prov: nil, source: nil, occurred_on: nil)
    require_merge_voice(:merged)
    merge_into(self.class.find_task(into), title:, reason:, prov:, source:, occurred_on:)
  end

  # The way an agent merges (G-08, P5-08): it asks the decider whether this task duplicates `into`. On a yes it merges,
  # and `task_merged` and `task_dropped` keep the verdict; on a no it is refused with the decider's reason and nothing
  # is written; with no decider on, or one down, it opens one `unificar-acao` proposal for the pair (the open one, if
  # there is one already), whose evidence says why the decider did not decide, and returns it. The owner merges at once,
  # with no decider asked; anyone else is refused as `merge` refuses them.
  def merge_or_propose(into:, title: nil, reason: nil, evidence: nil, prov: nil, source: nil, occurred_on: nil, decider: nil)
    if Current.voice == "agent"
      keep = self.class.find_task(into)
      refuse_merge_pair(keep)
      verdict, why = judged(decider || Memory::Decider.new, keep)

      if verdict.nil?
        propose_merge(keep, [ evidence.presence, why ].compact.join(" · "), prov:, source:, occurred_on:)
      elsif verdict.yes?
        merge_into(keep, title:, reason:, prov:, source:, occurred_on:, verdict:)
      else
        refuse_to(:merged, :decider_declined, into: keep.code, provider: verdict.provider,
          reason: verdict.reason || I18n.t("tasks.duplicates.decider_no_reason"))
      end
    else
      merge(into:, title:, reason:, prov:, source:, occurred_on:)
    end
  end

  # Undoes the merge into the task this one is a duplicate of, and reopens this one. What was edited since the merge
  # stays as it was edited: a field comes back only while it still holds what the merge wrote.
  def unmerge(reason: nil, prov: nil, source: nil, occurred_on: nil)
    require_merge_voice(:unmerged)
    keep = duplicate_of
    merging = keep && keep.events.where(action: "task_merged").order(id: :desc).find { it.particulars["from"] == code }
    refuse_to(:unmerged, :not_merged) unless merged? && merging
    merging = merging.particulars

    transaction do
      restored, kept = restore_fields(keep, merging)
      restore_people(keep, merging["people"])
      restore_blocks(keep, merging)
      keep.notes.where(body: merging["note"]).order(:id).last&.destroy!

      keep.track_event :unmerged, prov:, source:, occurred_on:, particulars: { from: code, restored:, kept: }.compact_blank
      reopen reason: reason.presence || I18n.t("tasks.duplicates.unmerged_reason", code: keep.code), prov:, source:, occurred_on:
    end
  end

  # Brain 2's `action not-dup`: this task and `other` were judged different, for a reason, and the pair leaves the scan.
  def not_duplicate(other, reason:, prov: nil, source: nil, occurred_on: nil)
    other = self.class.find_task(other)
    refuse_to(:not_duplicate, :reason_required, field: :reason) if reason.blank?
    refuse_to(:not_duplicate, :judge_pair) if other == self
    refuse_to(:not_duplicate, :already_judged, other: other.code) if duplicate_pairs.exists?(other:)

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
      refuse_merge_pair(keep)

      transaction do
        before = keep.merge_state
        keep.update!(merged_changes(keep, title))
        people = absorb_people(keep)
        added, removed = absorb_blocks(keep)
        note = I18n.t("tasks.notes.merged", code:, title: self.title)
        keep.notes.create!(body: note, author: Current.actor_kind)

        keep.track_event :merged, prov:, source:, occurred_on:, verdict:, particulars: {
          from: code, before:, after: keep.merge_state, people:, links_added: added, links_removed: removed, note:
        }
        drop reason: reason.presence || I18n.t("tasks.duplicates.merged_reason", code: keep.code), duplicate_of: keep,
          prov:, source:, occurred_on:, verdict:
      end
    end

    def refuse_merge_pair(keep)
      refuse_to(:merged, :merge_pair) if keep == self
      refuse_to(:merged, :merge_open, into: keep.code) unless open? && keep.open?
    end

    # The decider's verdict, or nil and why there is none: no decider on, or one that did not decide.
    def judged(decider, keep)
      if decider.available?
        [ decider.same_task?(self, keep), nil ]
      else
        [ nil, I18n.t("memory.decider.none") ]
      end
    rescue Memory::Decider::Unavailable => error
      [ nil, error.message ]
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

    def merged_changes(keep, title)
      changes = {}
      changes[:title] = title if title.present?
      changes[:link] = link if link.present? && keep.link.blank?
      changes.merge!(due_on:, due_suggested: false, due_reason: nil) if earlier_firm_due?(keep)
      changes
    end

    def earlier_firm_due?(keep)
      due_on && !due_suggested? && (keep.due_on.nil? || keep.due_suggested? || due_on < keep.due_on)
    end

    def absorb_people(keep)
      (people.order(:id).to_a + (owner == keep.owner ? [] : [ owner ]) - keep.people.to_a).uniq.each do
        keep.involvements.create!(person: it)
      end.map(&:slug)
    end

    # Blocks as [blocker, blocked] codes. The pair's own blocks go; this one's blockers block `into` too; what this one
    # unblocks, `into` unblocks, and an open task this one blocked is blocked by `into` instead, with the system's note.
    def absorb_blocks(keep)
      removed = TaskBlock.where(blocker: [ self, keep ], blocked: [ self, keep ]).includes(:blocker, :blocked).map do
        it.destroy!
        [ it.blocker.code, it.blocked.code ]
      end
      added = (blocked_by.order(:code).to_a - keep.blocked_by.to_a).map do
        keep.blocker_links.create!(blocker: it)
        [ it.code, keep.code ]
      end

      unblocks.order(:code).each do |other|
        if other.open?
          added << [ keep.code, other.code ] if other.move_blocker(from: self, to: keep)
          removed << [ code, other.code ]
        elsif !keep.unblocks.include?(other)
          keep.blocked_links.create!(blocked: other)
          added << [ keep.code, other.code ]
        end
      end

      [ added, removed ]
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
