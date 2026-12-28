# Brain 3's state in the shape of the oracle's dump (test/import/oracle/dump_state.py), for the parity test: each record
# as Brain stores it, and each derived value (late, age, progress, health, the board's status) as Brain computes it,
# under Brain 2's key. Where Brain keeps no such field, the key is left out, and test/import/allowed_differences.yml
# says why. Dates are ISO strings and absent texts "", as Brain 2 dumps them.
class Brain3State
  KANBAN = { "aberta" => "a fazer", "fazendo" => "fazendo", "aguardando" => "aguardando", "bloqueada" => "bloqueada", "fechada" => "feita",
    "descartada" => "descartada" }.freeze

  def to_h
    { "meta" => meta, "people" => people, "tasks" => tasks, "decisions" => decisions, "wins" => wins, "proposals" => proposals,
      "questions" => questions, "planning" => planning, "portfolio" => portfolio, "artifacts" => artifacts, "doc_links" => doc_links,
      "event_counts" => event_counts, "view_model" => view_model }
  end

  private
    def today
      Current.today
    end

    def iso(value)
      value&.iso8601
    end

    def text(value)
      value.to_s
    end

    def meta
      { "today" => iso(today), "owner" => Person.owner.slug, "total_events" => event_counts.values.sum, "distinct_event_types" => event_counts.size }
    end

    def people
      Person.where(merged_into_id: nil).includes(:aliases).order(:slug).map do |person|
        { "id" => person.slug, "name" => person.name, "aliases" => person.aliases.map(&:name).uniq.sort, "role" => text(person.role),
          "relation" => text(person.relation), "email" => text(person.email) }
      end
    end

    def tasks
      Task.includes(:owner, :project, :deliverable, :closure, :people, :blocked_by, :unblocks, :duplicate_of, duplicate_pairs: :other)
        .sort_by(&:code).map { task(it) }
    end

    def task(task)
      open = task.open?
      blocked = task.blocked_by.select(&:open?).map(&:code).sort

      { "id" => task.code, "title" => task.title, "owner" => task.owner.slug, "owner_name" => task.owner.name, "list" => task.list,
        "status" => blocked.any? && open ? "bloqueada" : task.status, "kanban" => KANBAN.fetch(blocked.any? && open ? "bloqueada" : task.status),
        "open" => open, "mine" => task.owner.owner?, "due" => iso(task.due_on), "due_in" => (open && task.due_on ? (task.due_on - today).to_i : nil),
        "due_suggested" => open && task.due_on.present? && task.due_suggested?, "due_reason" => text(task.due_reason),
        "overdue_days" => task.days_late, "late" => task.late?, "aging_days" => task.age, "effort_min" => task.effort_minutes,
        "priority" => task.priority, "parked" => open && task.parked?, "project" => task.project&.code, "goal" => task.project&.goal&.code,
        "deliverable" => task.deliverable&.code, "blocked" => blocked.any?, "blocked_by" => blocked,
        "blocked_by_all" => task.blocked_by.map(&:code).sort, "unblocks" => task.unblocks.map(&:code).sort, "people" => task.people.map(&:slug).sort,
        "link" => text(task.link), "origin" => text(task.origin), "prov" => text(task.prov), "opened" => iso(task.opened_on),
        "closed" => iso(closed_on(task)), "how" => text(task.closure&.how || task.drop_reason), "outcome" => text(task.closure&.outcome),
        "duplicate_of" => text(task.duplicate_of&.code), "not_dup" => task.duplicate_pairs.map { it.other.code }.sort }
    end

    # A closed task has its closure's day; a dropped one, the day its drop was recorded.
    def closed_on(task)
      if task.closed?
        task.closure.closed_on
      elsif task.dropped?
        task.events.where(action: %w[ task_dropped v2_action_dropped ]).maximum(:occurred_on)
      end
    end

    def decisions
      Decision.includes(:decided_by, :superseded_by, :supersedes, project: :goal).order(:code).map do |decision|
        { "id" => decision.code, "title" => decision.title, "date" => iso(decision.decided_on), "decided_by" => decision.deciders.order(:id).map { it.person.slug },
          "project" => decision.project&.code, "goal" => decision.project&.goal&.code, "context" => text(decision.context),
          "rationale" => text(decision.rationale), "status" => decision.status, "supersedes" => decision.supersedes.map(&:code).min,
          "superseded_by" => decision.superseded_by&.code, "prov" => text(decision.prov) }
      end
    end

    def wins
      Win.includes(:ref).order(:code).map do |win|
        { "id" => win.code, "title" => win.title, "date" => iso(win.delivered_on), "ref" => win.ref&.code, "project" => win.project&.code,
          "result" => text(win.result), "evidence" => text(win.evidence), "impact" => text(win.impact), "prov" => text(win.prov) }
      end
    end

    def proposals
      Proposal.includes(:target, :into).order(:code).map do |proposal|
        { "id" => proposal.code, "kind" => proposal.kind, "summary" => proposal.summary, "target" => text(proposal.target&.code || proposal.target_code),
          "evidence" => text(proposal.evidence), "status" => proposal.status, "date" => iso(proposal.proposed_on), "quote" => text(proposal.reason),
          "into" => text(proposal.into&.code), "issue_title" => text(proposal.issue_title), "issue_body" => text(proposal.issue_body) }
      end
    end

    def questions
      Question.order(:code).map do |question|
        { "id" => question.code, "text" => question.text, "options" => question.options, "context" => question.context.sort, "run" => text(question.run),
          "kind" => question.kind, "status" => question.status, "answer" => text(question.answer), "free" => question.free, "how" => text(question.how),
          "reason" => text(question.drop_reason), "prov" => text(question.prov), "asked" => iso(question.asked_on), "answered" => iso(question.answered_on) }
      end
    end

    def planning
      tree = PlanningTree.new.goals
      { "goals" => tree.map { goal(it) }, "projects" => tree.flat_map(&:projects).sort_by(&:id).map { project(it) } }
    end

    def goal(node)
      { "id" => node.id, "title" => node.title, "status" => node.status, "horizon" => iso(node.horizon), "why" => Goal.find_by!(code: node.id).why,
        "progress" => progress(node.progress), "declared" => declared(node.declared), "health" => node.health.level, "health_label" => node.health.label,
        "health_from" => node.health.from, "health_reason" => node.health.reason, "projects" => node.projects.map(&:id).sort }
    end

    def project(node)
      { "id" => node.id, "title" => node.title, "goal" => Project.find_by!(code: node.id).goal.code, "status" => node.status, "owner" => node.owner,
        "progress" => progress(node.progress), "declared" => declared(node.declared),
        "health" => { "label" => node.health.label, "level" => node.health.level, "reason" => node.health.reason },
        "deliverables" => node.deliverables.sort_by(&:id).map do |deliverable|
          { "id" => deliverable.id, "title" => deliverable.title, "status" => deliverable.status, "due" => iso(deliverable.due),
            "done_date" => iso(deliverable.done_date), "weight" => deliverable.weight, "overdue_days" => deliverable.overdue_days,
            "due_in" => deliverable.due_in }
        end }
    end

    def progress(progress)
      { "done" => progress.done, "total" => progress.total, "weight_done" => progress.weight_done, "weight_total" => progress.weight_total,
        "pct" => progress.pct&.to_i }
    end

    def declared(declared)
      { "pct" => declared[:pct], "note" => text(declared[:note]), "date" => iso(declared[:date]) } if declared
    end

    def portfolio
      processes = Processes::Process.order(:code).to_a
      opportunities = Opportunities::Opportunity.order(:code).to_a
      portfolio = Opportunities::Portfolio.new

      { "areas" => Area.order(:slug).map { area(it, processes, opportunities) }, "processes" => processes.map { process(it, opportunities) },
        "opportunities" => opportunities.map { opportunity(it) }, "funnel" => portfolio.funnel.transform_keys(&:to_s), "ranking" => portfolio.ranking,
        "matrix" => Opportunities::Matrix.new.quadrants }
    end

    def area(area, processes, opportunities)
      { "id" => area.slug, "name" => area.name, "aliases" => area.aliases, "note" => text(area.note),
        "processes" => processes.count { it.area_slug == area.slug && it.active? }, "opportunities" => opportunities.count { it.area_slug == area.slug } }
    end

    def process(process, opportunities)
      names = Person.where(slug: process.executor_slugs).to_h { [ it.slug, it.name ] }

      { "id" => process.code, "title" => process.title, "area" => process.area_slug, "owner" => process.owner_slug,
        "owner_name" => Person.find_by(slug: process.owner_slug)&.name, "executors" => process.executor_slugs,
        "executor_names" => process.executor_slugs.map { names[it] }, "recurrence" => process.recurrence, "per_month" => process.per_month,
        "duration_min" => process.duration_minutes, "tools" => process.tools, "io" => text(process.io), "pains" => process.pains,
        "maturity" => process.maturity, "notes" => process.notes, "status" => process.status, "retired_reason" => text(process.retired_reason),
        "hours_month" => process.hours_per_month, "prov" => text(process.prov),
        "opportunities" => opportunities.select { it.process_code == process.code }.map(&:code) }
    end

    def opportunity(opportunity)
      project = Project.find_by(code: opportunity.project_code)

      { "id" => opportunity.code, "title" => opportunity.title, "area" => opportunity.area_slug, "process" => opportunity.process_code,
        "kind" => opportunity.kind, "problem" => text(opportunity.problem), "suggestion" => text(opportunity.suggestion), "gain" => text(opportunity.gain),
        "hours_saved" => opportunity.hours_saved, "status" => opportunity.status, "impact" => opportunity.impact, "confidence" => opportunity.confidence,
        "ease" => opportunity.ease, "score" => opportunity.score, "ice_suggested" => opportunity.ice_suggested, "ice_reason" => text(opportunity.ice_reason),
        "goal" => opportunity.goal_code, "project" => opportunity.project_code, "deliverable" => opportunity.deliverable_code,
        "goal_title" => Goal.find_by(code: opportunity.goal_code)&.title, "project_title" => project&.title,
        "deliverable_title" => Deliverable.find_by(code: opportunity.deliverable_code)&.title,
        "project_progress" => (progress(project.progress) if project),
        "promoted" => text(opportunity.promoted_level), "people" => opportunity.people,
        "people_names" => opportunity.people.map { Person.find_by(slug: it)&.name }, "evidence" => opportunity.evidence,
        "evidence_count" => opportunity.evidence_count, "prov" => text(opportunity.prov) }
    end

    # Keyed by the RAW file each was written from, the one name both Brains share.
    def artifacts
      raws = Event.where(action: "original_captured").pluck(:eventable_id, :source).to_h
      Artifact.includes(:people).map do |artifact|
        { "raw" => raws[artifact.original_id], "kind" => artifact.kind, "title" => artifact.title, "date" => iso(artifact.occurred_on),
          "raw_exists" => artifact.original.file.attached?, "people" => artifact.people.map(&:slug).sort, "projects" => artifact.project_codes.sort,
          "deliverable" => text(artifact.deliverable_code), "summary" => text(artifact.summary), "prov" => text(artifact.prov) }
      end.sort_by { it["raw"].to_s }
    end

    def doc_links
      DocLink.order(:target_code, :id).map do |link|
        { "target" => link.target_code, "ref" => link.ref, "kind" => link.kind, "title" => text(link.title), "date" => iso(link.linked_on),
          "watch" => link.watch }
      end
    end

    def event_counts
      @event_counts ||= Event.where("action LIKE 'v2\\_%' ESCAPE '\\'").pluck(:particulars).map { it.dig("v2", "type") }.tally.sort.to_h
    end

    def view_model
      # Brain 2's `mine_open` has the parked ones, which Início leaves out (counts-mine-open, Q-35): what was imported is told by its count.
      { "counts" => Cockpit.new.numbers.merge(mine_open: Task.active.mine.count).transform_keys(&:to_s) }
    end
end
