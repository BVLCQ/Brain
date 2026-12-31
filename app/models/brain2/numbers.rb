# What the import's check report counts in Brain (spec/09 §3), from what the import wrote: the Brain 2 events kept
# as history, by type; the open items; each goal's progress and health as Brain computes them; the highest code of each
# sequence; the originals copied; and the declarations of progress a later one took the place of. Counts only, never content (A-07).
class Brain2::Numbers
  def to_h
    { "events" => events, "tasks" => tasks, "late_tasks" => Task.late.count, "open_proposals" => Proposal.pending.count,
      "open_questions" => Question.pending.count, "goals" => goals, "codes" => codes, "originals" => Original.count,
      "earlier_progress" => ProgressDeclaration.group(:node_type, :node_id).count.values.sum { it - 1 } }
  end

  private
    def events
      Event.where("action LIKE 'v2\\_%' ESCAPE '\\'").group(Arel.sql("json_extract(particulars, '$.v2.type')")).count.sort.to_h
    end

    def tasks
      Task.group(:list, :status).count.sort.to_h { |(list, status), count| [ "#{list}/#{status}", count ] }
    end

    def goals
      goals = Goal.includes(projects: :deliverables).sort_by(&:code_number)
      movement = Project::Movement.new(goals.flat_map(&:projects))

      goals.map do |goal|
        health = goal.health(movement:)
        { "code" => goal.code, "progress" => Progress.of(goal.plan_deliverables).pct, "health" => health.level, "from" => health.from }
      end
    end

    def codes
      IdSequence.order(:prefix).to_h { [ it.prefix, it.last_number ] }
    end
end
