module Focus
  # `focus.show` (Brain 2's `focus show`): the plan that is proposed, or any by its code, as an agent shows it to the owner: the
  # days, each block with its task, what found no room, his tasks that lack a due date or an effort, how old the calendar it
  # went around is, what changed since, and what stands in his calendar with what each send would take there: the payload he
  # reads, the digest his yes is to, and why it could not leave now.
  class ShowPlan
    def self.call(params)
      plan = params["plan"] ? Plan.find_by_code!(params["plan"]) : Plan.proposed
      plan ? of(plan) : { "plan" => nil, "incomplete" => Draft.new.incomplete.map(&:code) }
    end

    def self.of(plan)
      draft = Draft.new
      zone = draft.now.time_zone
      titles = Brain::Extensions::Tasks.find(plan.blocks.map(&:task) + plan.left_out.pluck("task")).transform_values(&:title)

      { "plan" => plan.code, "status" => plan.status, "starts_on" => plan.starts_on.iso8601, "ends_on" => plan.ends_on.iso8601, "seal" => plan.digest,
        "blocks" => plan.blocks.map { |block|
          { "block" => block.number, "task" => block.task, "title" => titles[block.task], "starts_at" => block.starts_at.in_time_zone(zone).iso8601,
            "ends_at" => block.ends_at.in_time_zone(zone).iso8601, "minutes" => block.minutes, "moved" => block.moved } },
        "left_out" => plan.left_out.map { it.merge("title" => titles[it["task"]]) }, "incomplete" => draft.incomplete.map(&:code),
        "calendar" => { "read_at" => draft.agenda.read_at&.iso8601, "trouble" => draft.agenda.trouble, "unread" => draft.agenda.unread, "last_day" => draft.agenda.last_day&.iso8601 },
        "changes" => plan.changes(draft), "on_calendar" => on_calendar(plan, draft.now) }
    end

    def self.on_calendar(plan, now)
      standing = Standing.new(now:)
      sends = { "apply" => (Delivery.putting(plan, now:, standing:) if plan.proposed?), "remove" => Delivery.taking(plan, now:, standing:) }

      OnCalendar.new(plan, standing, now:).to_h.merge("sending" => Brain::Extensions::Calendar.at_work?, "plans" => standing.plans,
        **sends.transform_values { it && { "digest" => it.digest, "trouble" => it.trouble, "payload" => it.payload } })
    end
  end
end
