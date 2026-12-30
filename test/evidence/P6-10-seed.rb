# What P6-10's pictures show, over the demo (bin/rails demo:reset): a Brain that had the switches Agenda and Drive on before they went, and a week of
# Foco in the calendar whose tasks he then closed. The plan went in by the real send, with the tests' fake agent on the tests' fake calendar, in a home
# folder of its own that is removed. No agent runs, and nothing is sent.
%w[ fake_harness_machine fake_calendar connectors_alone ].each { require "./test/support/#{it}" }

Class.new do
  include ConnectorsAlone, FakeCalendar

  def initialize = @harness_machine = Harness.machine = FakeHarnessMachine.new
  def acting_as(who, &) = Current.set(presence: who.to_s, via: "ui", &)
  def connect_agent = Harness.of("claude-code").update!(mcp_registered: true)

  def fill
    acting_as(:owner) { Extension.turn_on("google", consent: %w[ docs ]) && Extension.turn_on("focus", consent: %w[ focus ]) }
    open_the_calendar
    acting_as(:owner) { Shift.delete_all; (1..7).each { |day| Shift.create!(weekday: day, start_time: "08:00", end_time: "12:00") } }
    plan = acting_as(:owner) { Focus::Plan.make }
    acting_as(:owner) { ExtensionCommand.served.find { it.name == "focus.apply" }.call("code" => plan.code, "seal" => plan.digest) }
    Run.order(:id).last.execute_now
    Task.where(code: plan.blocks.map(&:task)).update_all(status: "fechada")
    tools = DoorSetting.of(%w[ docs focus ]).flat_map(&:tools).uniq
    Run.create!(kind: "connection_probe", status: "concluido", presence: "owner", actor_kind: "owner", arguments: { "connection" => "google", "harness" => Harness.of("claude-code").id })
    Connections::Probe.create!(connection: "google", status: "ok", tools: tools.map { |name| { "name" => name, "inputs" => [] } })
    @harness_machine.remove
  end
end.new.fill

{ "calendar" => "11aafa49beea64c91a6bba28f2cb3ffa4df373e6bad155abf7b6cbb246748dd7", "drive" => "395dbc024fca398bf97c420078ec10acca8e25c1df20ef337b9a2b6331c21c85" }.each do |door, consent| # secret-scan: allow
  row = DoorSetting.new(door:, enabled: true, declaration_fingerprint: consent).tap { it.save!(validate: false) }
  row.events.create!(action: "door_setting_enabled", presence: "owner", actor_kind: "owner", occurred_on: Current.today, prov: "declarado", particulars: { door: })
end
