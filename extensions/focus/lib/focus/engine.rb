module Focus
  # The `focus` extension (J-01, B-14, N-02): the FOCUS- record type, the commands that plan the week and let the owner move
  # it, its page and Início's block, through the public extension API only (spec/11 §4). The schedule is worked out by
  # Focus::Planner: no command takes one, and only the owner's changes to a block take a time.
  class Engine < ::Rails::Engine
    isolate_namespace Focus

    # A block of the plan on the owner's screen: `seal` is the digest of the plan he was looking at.
    BLOCK = {
      plan: { type: :string, code: true, max: 20, required: true, input: :hidden },
      block: { type: :integer, min: 1, max: 500, required: true, input: :hidden },
      seal: { type: :string, code: true, max: 64, required: true, input: :hidden }
    }.freeze
    MOVE = {
      day: { type: :string, code: true, max: 10, input: :select, choices: ->(values) { MoveBlock.days(values) } },
      start: { type: :string, code: true, max: 5 },
      end: { type: :string, code: true, max: 5 }
    }.freeze
    # What a send takes: the plan, and the digest of what an agent that relays him showed him.
    SENT = { code: BLOCK[:plan], digest: { type: :string, code: true, max: 64, input: :none } }.freeze
    SAMPLE = { plan: "FOCUS-0001", block: 1, seal: "4b7a0d12" }.freeze

    def self.register_points(ext)
      ext.record_type :plan, model: "Focus::Plan", prefix: "FOCUS"

      ext.command "focus.show", summary: "focus.commands.show", kind: "read", with: "Focus::ShowPlan", path: "/focus/show",
        params: { plan: { type: :string, code: true, max: 20 } }, example: { plan: "FOCUS-0001" }, ui: "focus.commands.show_no_ui"
      ext.command "focus.plan", summary: "focus.commands.plan", kind: "fact", inverse: "events.undo", owner_word: :guarded, attended: true,
        with: "Focus::MakePlan", path: "/focus/plan", params: {}, example: {}, ui: true
      ext.command "focus.move", summary: "focus.commands.move", kind: "owner_act", inverse: "events.undo",
        with: "Focus::MoveBlock", path: "/focus/move", params: BLOCK.merge(MOVE), example: SAMPLE.merge(day: "2026-12-15", start: "05:00", end: "06:30"), ui: true
      ext.command "focus.take_out", summary: "focus.commands.take_out", kind: "owner_act", inverse: "events.undo",
        with: "Focus::TakeOutBlock", path: "/focus/take_out", params: BLOCK, example: SAMPLE, ui: true
      ext.command "focus.file", summary: "focus.commands.file", kind: "read", with: "Focus::ShowFile", path: "/focus/file",
        params: { plan: { type: :string, code: true, max: 20 } }, example: { plan: "FOCUS-0001" }, ui: true
      ext.command "focus.apply", summary: "focus.commands.apply", kind: "door", gate: "exact_payload", inverse: "focus.remove",
        with: "Focus::PutOnCalendar", path: "/focus/apply", params: SENT.merge(seal: BLOCK[:seal]), example: { code: SAMPLE[:plan], seal: SAMPLE[:seal] }, ui: true
      ext.command "focus.remove", summary: "focus.commands.remove", kind: "door", gate: "exact_payload", inverse: "focus.apply",
        with: "Focus::TakeOffCalendar", path: "/focus/remove", params: SENT, example: { code: SAMPLE[:plan] }, ui: true
      ext.command "focus.remove_closed", summary: "focus.commands.remove_closed", kind: "fact", inverse: "events.undo"
      ext.routine :remove_closed, with: "Focus::RemoveClosed", command: "focus.remove_closed"
      ext.review_item_kind :focus_plan, label: "focus.review.label", filter: "foco", items: "Focus::Waiting"

      ext.nav_item :foco, label: "focus.page.title", path: "/foco"
      ext.page :foco, path: "/foco", title: "focus.page.title", template: "focus/pages/week", with: "Focus::WeekPage"
      ext.home_block :week, label: "focus.block.title", template: "focus/blocks/week", with: "Focus::HomeBlock"
    end
  end
end
