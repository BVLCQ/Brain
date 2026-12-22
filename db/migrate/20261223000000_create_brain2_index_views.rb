# frozen_string_literal: true

# Brain 2's index tables (the `FRESH/_index/brain.sqlite` projection of its ledger, P4-04a) as SQL views over Brain's
# own tables, so the SQL a Brain 2 agent ran against the index keeps answering against the ledger (spec/02 §3, spec/09).
# Each view holds its Brain 2 table's name and columns, with a comment where Brain keeps the fact under another name or
# does not hold it.
#
# Where the name cannot be a view, Brain's own table holds it: `decisions`, `people`, `artifacts`, `proposals`,
# `questions` and `events` are Brain tables (a SQLite view never shadows a table). Those answer through Brain2::Index's
# own queries, in Brain 2's shapes. `meta`, `fts` and `fts_docs` (the derived search index: Brain searches with
# Search::Query) and `feedbacks` (no Brain records: the importer keeps them as history events) have no view.
class CreateBrain2IndexViews < ActiveRecord::Migration[8.1]
  def up
    # Brain 2's `actions`: one task, with the owner's slug for its id, the day it closed (a closure, or the drop's
    # event), the last day an event moved it, and the three state flags Brain computed at index time. A task's project
    # rides with it (a deliverable brings its project along, as the writes set it). `is_overdue` cannot hold a day in
    # a view, so it is read-time here (UTC date); the tool computes it with the day bound, as Brain 2's queries did.
    execute <<~SQL
      CREATE VIEW actions AS
      SELECT tasks.code AS id,
             tasks.title,
             owner.slug AS owner,
             tasks.list,
             tasks.status,
             tasks.due_on AS due,
             tasks.due_suggested,
             tasks.priority,
             tasks.parked,
             project.code AS project,
             deliverable.code AS deliverable,
             tasks.opened_on AS opened,
             CASE
               WHEN tasks.status = 'fechada' THEN
                 (SELECT closures.closed_on FROM closures WHERE closures.task_id = tasks.id)
               WHEN tasks.status = 'descartada' THEN
                 (SELECT MAX(events.occurred_on) FROM events
                   WHERE events.eventable_type = 'Task' AND events.eventable_id = tasks.id
                     AND events.action IN ('task_dropped', 'v2_action_dropped'))
             END AS closed,
             COALESCE(
               (SELECT MAX(events.occurred_on) FROM events
                 WHERE events.eventable_type = 'Task' AND events.eventable_id = tasks.id),
               tasks.opened_on) AS last_activity,
             tasks.source,
             tasks.prov,
             tasks.status NOT IN ('fechada', 'descartada') AS is_open,
             (tasks.status NOT IN ('fechada', 'descartada') AND tasks.parked = 0
               AND tasks.due_on IS NOT NULL AND tasks.due_on < date('now')) AS is_overdue,
             EXISTS (SELECT 1 FROM task_blocks
                      JOIN tasks blocker ON blocker.id = task_blocks.blocker_id
                      WHERE task_blocks.blocked_id = tasks.id
                        AND blocker.status NOT IN ('fechada', 'descartada')) AS is_blocked
      FROM tasks
      JOIN people owner ON owner.id = tasks.owner_id
      LEFT JOIN projects project ON project.id = tasks.project_id
      LEFT JOIN deliverables deliverable ON deliverable.id = tasks.deliverable_id
    SQL

    # Brain 2's `deliveries`: one win, with whatever it cites (an action, a project or a deliverable) by its code.
    execute <<~SQL
      CREATE VIEW deliveries AS
      SELECT wins.code AS id,
             wins.title,
             wins.delivered_on AS date,
             COALESCE(ref_task.code, ref_project.code, ref_deliverable.code) AS ref,
             wins.result,
             wins.impact,
             wins.source,
             wins.prov
      FROM wins
      LEFT JOIN tasks ref_task ON wins.ref_type = 'Task' AND ref_task.id = wins.ref_id
      LEFT JOIN projects ref_project ON wins.ref_type = 'Project' AND ref_project.id = wins.ref_id
      LEFT JOIN deliverables ref_deliverable ON wins.ref_type = 'Deliverable' AND ref_deliverable.id = wins.ref_id
    SQL

    # Brain 2's `aliases`: a folded name and the person's slug it answers to. Brain 2 also held every person's own
    # name, folded, in this table; Brain resolves a person's own name against `people` (Brain2::Index folds it).
    execute <<~SQL
      CREATE VIEW aliases AS
      SELECT person_aliases.folded_name AS alias_fold, people.slug AS person_id
      FROM person_aliases
      JOIN people ON people.id = person_aliases.person_id
    SQL

    # Brain 2's `planning`: every goal, project and deliverable, with the progress by weight of the deliverables not
    # cancelled (1.0 when every one is done), as Brain computed it at index time.
    execute <<~SQL
      CREATE VIEW planning AS
      SELECT deliverables.code AS id,
             'deliverable' AS kind,
             projects.code AS parent,
             deliverables.title,
             deliverables.state AS status,
             deliverables.due_on AS due,
             deliverables.done_on AS done,
             deliverables.weight,
             CASE WHEN deliverables.state = 'feito' THEN 1.0 ELSE 0.0 END AS progress
      FROM deliverables
      JOIN projects ON projects.id = deliverables.project_id
      UNION ALL
      SELECT projects.code,
             'project',
             goals.code,
             projects.title,
             projects.status,
             NULL,
             NULL,
             NULL,
             (SELECT CASE WHEN SUM(counted.weight) > 0
                    THEN SUM(CASE WHEN counted.state = 'feito' THEN counted.weight ELSE 0 END) * 1.0 / SUM(counted.weight) END
               FROM deliverables counted
               WHERE counted.project_id = projects.id AND counted.state <> 'cancelado')
      FROM projects
      JOIN goals ON goals.id = projects.goal_id
      UNION ALL
      SELECT goals.code,
             'goal',
             NULL,
             goals.title,
             goals.status,
             NULL,
             NULL,
             NULL,
             (SELECT CASE WHEN SUM(counted.weight) > 0
                    THEN SUM(CASE WHEN counted.state = 'feito' THEN counted.weight ELSE 0 END) * 1.0 / SUM(counted.weight) END
               FROM deliverables counted
               JOIN projects counted_project ON counted_project.id = counted.project_id
               WHERE counted_project.goal_id = goals.id AND counted.state <> 'cancelado')
      FROM goals
    SQL

    # Brain 2's `processes`: one process, with Brain's runs a month (the recurrence's rate, else the counted per
    # month) turned into hours as Brain 2's `hours_month` did, and the rest of the record as Brain 2's `data` JSON.
    execute <<~SQL
      CREATE VIEW processes AS
      SELECT id,
             title,
             area,
             CASE WHEN runs IS NOT NULL AND duration_minutes IS NOT NULL
                  THEN ROUND(runs * duration_minutes / 60.0 * MAX(1, json_array_length(executor_slugs)), 2) END AS hours_month,
             json_object('io', io) AS data
      FROM (
        SELECT code AS id, title, area_slug AS area, executor_slugs, duration_minutes, io,
               CASE processes_processes.recurrence WHEN 'diaria' THEN 21.0 WHEN 'semanal' THEN 4.33
                    WHEN 'quinzenal' THEN 2.17 WHEN 'mensal' THEN 1.0 WHEN 'trimestral' THEN 1.0 / 3.0
                    ELSE processes_processes.per_month END AS runs
        FROM processes_processes
      )
    SQL

    # Brain 2's `opportunities`: one opportunity, with the ICE score its impact, confidence and ease make (null while
    # any of them is missing) and the problem, suggestion and gain as Brain 2's `data` JSON.
    execute <<~SQL
      CREATE VIEW opportunities AS
      SELECT code AS id,
             title,
             area_slug AS area,
             status,
             impact * confidence * ease AS ice,
             ice_suggested,
             json_object('problem', problem, 'suggestion', suggestion, 'gain', gain) AS data
      FROM opportunities_opportunities
    SQL

    # Brain 2's `edges`: what points at what, in Brain 2's relations, from the tables Brain holds them in. An
    # artifact is named by its original's code, where Brain 2 named it by its vault path.
    execute <<~SQL
      CREATE VIEW edges AS
      SELECT decisions.code AS src, 'decided_by' AS rel, people.slug AS dst
        FROM deciders
        JOIN decisions ON decisions.id = deciders.decision_id
        JOIN people ON people.id = deciders.person_id
      UNION ALL
      SELECT tasks.code, 'owner', people.slug
        FROM tasks JOIN people ON people.id = tasks.owner_id
      UNION ALL
      SELECT tasks.code, 'person', people.slug
        FROM involvements
        JOIN tasks ON tasks.id = involvements.task_id
        JOIN people ON people.id = involvements.person_id
      UNION ALL
      SELECT tasks.code, 'project', project.code
        FROM tasks
        JOIN projects project ON project.id = tasks.project_id
      UNION ALL
      SELECT decisions.code, 'project', projects.code
        FROM decisions JOIN projects ON projects.id = decisions.project_id
      UNION ALL
      SELECT blocked.code, 'blocked_by', blocker.code
        FROM task_blocks
        JOIN tasks blocked ON blocked.id = task_blocks.blocked_id
        JOIN tasks blocker ON blocker.id = task_blocks.blocker_id
      UNION ALL
      SELECT blocker.code, 'unblocks', blocked.code
        FROM task_blocks
        JOIN tasks blocked ON blocked.id = task_blocks.blocked_id
        JOIN tasks blocker ON blocker.id = task_blocks.blocker_id
      UNION ALL
      SELECT wins.code, 'action', tasks.code
        FROM wins JOIN tasks ON tasks.id = wins.ref_id AND wins.ref_type = 'Task'
      UNION ALL
      SELECT wins.code, 'action', projects.code
        FROM wins JOIN projects ON projects.id = wins.ref_id AND wins.ref_type = 'Project'
      UNION ALL
      SELECT wins.code, 'action', deliverables.code
        FROM wins JOIN deliverables ON deliverables.id = wins.ref_id AND wins.ref_type = 'Deliverable'
      UNION ALL
      SELECT successor.code, 'supersedes', superseded.code
        FROM decisions successor JOIN decisions superseded ON superseded.superseded_by_id = successor.id
      UNION ALL
      SELECT originals.code, 'artifact_person', people.slug
        FROM artifact_people
        JOIN artifacts ON artifacts.id = artifact_people.artifact_id
        JOIN originals ON originals.id = artifacts.original_id
        JOIN people ON people.id = artifact_people.person_id
      UNION ALL
      SELECT originals.code, 'artifact_project', json_each.value
        FROM artifacts
        JOIN originals ON originals.id = artifacts.original_id,
        json_each(artifacts.project_codes)
      UNION ALL
      SELECT opportunities_opportunities.code, 'opp_process', opportunities_opportunities.process_code
        FROM opportunities_opportunities WHERE opportunities_opportunities.process_code IS NOT NULL
      UNION ALL
      SELECT opportunities_opportunities.code, 'opp_area', opportunities_opportunities.area_slug
        FROM opportunities_opportunities
    SQL
  end

  def down
    execute "DROP VIEW IF EXISTS edges"
    execute "DROP VIEW IF EXISTS opportunities"
    execute "DROP VIEW IF EXISTS processes"
    execute "DROP VIEW IF EXISTS planning"
    execute "DROP VIEW IF EXISTS aliases"
    execute "DROP VIEW IF EXISTS deliveries"
    execute "DROP VIEW IF EXISTS actions"
  end
end
