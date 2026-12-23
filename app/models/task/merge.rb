# What merging a duplicate into the task that stays writes, worked out before anything is written
# (Task::Duplicable#merge_plan), frozen: the two tasks as they stand (title, link, due, owner, people, blockers and what
# they block), what the one that stays ends up with, the status the duplicate leaves, the reason it is dropped for, and
# the other open proposals the merge settles, as the sweep will (Proposal::Sweepable), but the one being accepted. It is
# the one source of the three things that must agree (ADR-0003, #102): `lines` is what the gate shows, `to_h` is what
# the owner's ticket binds, and `merge` writes these values and no others. A task's other fields (its effort, priority,
# list, notes) are no part of a merge, so they are neither shown nor bound.
class Task::Merge < Data.define(:from, :into, :result, :leaving, :reason, :settles)
  # The fields of the task that stays a merge may change, as its event records them.
  FIELDS = %i[ title link due_on due_suggested due_reason ].freeze
  SHOWN = %i[ title link due people blocked_by blocks ].freeze

  class << self
    def plan(duplicate, keep, title:, reason:, deciding: [], by_owner: Current.owner_voice?)
      from, into = side(duplicate), side(keep)
      result = result(from, into, title)
      dues = Task::DUE_FIELDS.map(&:to_sym).all? { result[it] == into[it] } ? {} : { keep => result[:due_on] }

      new(from:, into:, result:, leaving: duplicate.status, reason:, settles: settles(duplicate, keep, dues:, except: deciding, by_owner:))
    end

    private
      def side(task)
        { code: task.code, title: task.title, link: task.link.presence, due_on: task.due_on, due_suggested: task.due_suggested, due_reason: task.due_reason,
          owner: person(task.owner), people: task.people.order(:id).map { person(it) },
          blocked_by: task.blocked_by.order(:code).map { other(it) }, blocks: task.unblocks.order(:code).map { other(it) } }.freeze
      end

      # The merge records an event on the task that stays, on the duplicate it drops, and on each task whose blocker moves.
      def settles(duplicate, keep, **act)
        tasks = [ duplicate, keep, *duplicate.unblocks.active.excluding(keep) ]

        # `touching` settles an update only by ending the task: what the owner does to another matter is no answer to it (#70).
        Proposal::Settlement.of(tasks, leaving: { duplicate => "descartada" }, touching: [ keep ], into: keep, merging: true, **act)
      end

      def person(person) = { slug: person.slug, name: person.name }
      def other(task) = { code: task.code, title: task.title, status: (task.status unless task.open?) }

      # The one that stays takes a new title if given, the duplicate's link when it has none, its firm due when that is
      # earlier or its own is missing or only suggested, its people (and its owner, when another), and its blocks, but
      # those between the two.
      def result(from, into, title)
        { **into, title: title || into[:title], link: into[:link] || from[:link], **(earlier_firm_due?(from, into) ? firm(from) : {}),
          people: into[:people] | from[:people] | ([ from[:owner] ] - [ into[:owner] ]),
          blocked_by: others(from, into, :blocked_by), blocks: others(from, into, :blocks) }.freeze
      end

      def earlier_firm_due?(from, into)
        from[:due_on] && !from[:due_suggested] && (into[:due_on].nil? || into[:due_suggested] || from[:due_on] < into[:due_on])
      end

      def firm(from) = { due_on: from[:due_on], due_suggested: false, due_reason: nil }

      def others(from, into, side)
        (into[side] | from[side]).reject { it[:code].in?([ from[:code], into[:code] ]) }.sort_by { it[:code] }
      end
  end

  def before = into.slice(*FIELDS).as_json
  def after = result.slice(*FIELDS).as_json
  def changes = result.slice(*FIELDS).reject { |field, value| into[field] == value }

  # The slugs of the people the one that stays gains.
  def joining = (result[:people] - into[:people]).pluck(:slug)

  # Blocks as [blocker, blocked] codes. This one's blockers block the one that stays too, and what it blocks is blocked by
  # the one that stays.
  def links_added
    (result[:blocked_by] - into[:blocked_by]).map { [ it[:code], into[:code] ] } + (result[:blocks] - into[:blocks]).map { [ into[:code], it[:code] ] }
  end

  # Each change to a title, a link, a person or a blocker, as the task's own command would record it ([ code, verb,
  # particulars ]), so the owner's word is asked of a merge as it is of that command (Task::PairRuling).
  def acts
    edited = changes.slice(:title, :link, :due_on)

    [ *([ [ into[:code], :updated, { before: into.slice(*edited.keys), after: edited } ] ] if edited.any?),
      *joining.map { [ into[:code], :involved, { person: it } ] },
      *links_added.map { |blocker, blocked| [ blocked, :blocked, { blocked_by: blocker } ] },
      *links_removed.map { |blocker, blocked| [ blocked, :unblocked, { blocked_by: blocker } ] } ]
  end

  # The pair's own blocks go, and an open task the duplicate blocked is not blocked by it any more.
  def links_removed
    between + moved.map { [ from[:code], it ] }
  end

  # The open tasks whose blocker changes from the duplicate to the one that stays.
  def moved
    from[:blocks].reject { it[:status] || it[:code] == into[:code] }.pluck(:code)
  end

  # What the owner reads: each field of the two tasks as it stands, and what the one that stays ends up with. A field
  # neither has is left out. Then each proposal the merge settles, and how it ends.
  def lines
    [ words(:into, from: code(from), into: code(into)), *SHOWN.filter_map { field_line(it) },
      words(:dropped, from: code(from), status: status(leaving), reason:), *settles.map(&:line) ]
  end

  private
    def between
      [ ([ from[:code], into[:code] ] if from[:blocks].pluck(:code).include?(into[:code])),
        ([ into[:code], from[:code] ] if into[:blocks].pluck(:code).include?(from[:code])) ].compact
    end

    def field_line(field)
      stays, leaves, ends = [ into, from, result ].map { value(field, it) }

      if stays || leaves
        words(:field, field: words(field), into: code(into), stays: stays || words(:none), from: code(from), leaves: leaves || words(:none), ends: ends || words(:none))
      end
    end

    def value(field, side)
      case field
      when :title, :link then side[field].presence
      when :due then due(side)
      when :people then Gate::Line.join([ words(:owner, name: side[:owner][:name]), *(side[:people] - [ side[:owner] ]).pluck(:name) ])
      else Gate::Line.join(side[field].map { blocker(it) }) if side[field].any?
      end
    end

    def blocker(task)
      task[:status] ? words(:closed_blocker, code: code(task), title: task[:title], status: status(task[:status])) : words(:blocker, code: code(task), title: task[:title])
    end

    def due(side)
      if (day = side[:due_on])
        day = words(:suggested, day:) if side[:due_suggested]
        side[:due_reason].present? ? Gate::Line.join([ day, side[:due_reason] ], side[:due_suggested] ? ": " : ", ") : Gate::Line.join([ day ])
      end
    end

    def code(task) = Gate::Line.id(task[:code])
    def status(status) = Gate::Line.say("agent_text.statuses.#{status}")
    def words(key, **values) = Gate::Line.say("tasks.merge_plan.#{key}", **values)
end
