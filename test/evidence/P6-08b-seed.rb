# What P6-08b's pictures show, over the demo (bin/rails demo:reset). What takes turns went by the real sends, with the tests' fake agent on the tests' fake
# Drive and calendar, in a home folder of its own that is removed; Docs answers in one turn, so its rows are as Doors::AgentRun leaves them. No agent runs,
# and nothing is sent.
require "active_support/testing/time_helpers"
%w[ fake_harness_machine fake_drive fake_doc_body fake_one_pagers fake_copies fake_calendar connectors_alone ].each { require "./test/support/#{it}" }

Current.set(presence: "owner", via: "ui") { Extension.turn_on("google", consent: %w[ docs ]) }

module Seeding
  include ActiveSupport::Testing::TimeHelpers, ConnectorsAlone

  def initialize = @harness_machine = Harness.machine = FakeHarnessMachine.new
  def acting_as(who, &) = Current.set(presence: who.to_s, via: "ui", &)
  def connect_agent = Harness.of("claude-code").update!(mcp_registered: true)
  def command(name, **body) = acting_as(:owner) { ExtensionCommand.served.find { it.name == name }.call(body.stringify_keys) }
  def go(...) = command(...).then { Run.order(:id).last.execute_now }
  def ago(time, &) = travel_to(time.ago, &)
end

Class.new do
  include Seeding, FakeCopies

  def fill
    now = %w[ OPP-0001 OPP-0003 ]
    ago(9.days) { open_the_drive; command("opportunity_drive.sync"); with_connectors_alone { round } }
    ago(6.days) { drive.delete(folder(now.last)); self.dies, self.late = :after, true; go("opportunity_drive.make", code: now.last); self.dies = self.late = nil }
    ago(5.days) { go("opportunity_drive.page_make", code: now.first, detail: "## Proposta\nConferir o caixa com o extrato, todo dia.") }
    ago(4.days) do
      acting_as(:owner) { Opportunities::Opportunity.find_by!(code: now.first).rename("Caixa conferido todo dia") }
      go("opportunity_drive.rename", code: now.first, digest: OpportunityDrive::Entry.find!(now.first).to_rename.digest)
    end
    ago(2.days) { put "OPP-0002: pasta da Marina-demo"; self.bends = ->(document, asked) { asked["act"] ? document : { nada: 1 } }; go("opportunity_drive.make", code: now.first); self.bends = nil }
    ago(1.hour) do
      answer = @harness_machine.answer
      @harness_machine.answer = ->(call) { call.argv[2].start_with?("Ponha na lixeira") ? raise(Interrupt) : answer.call(call) }
      go("opportunity_drive.page_remove", code: now.first)
    rescue Interrupt
      nil
    end
    @harness_machine.remove
  end

  def folder(code) = drive.keys.find { drive[it]["name"].include?(code) }
end.new.fill

Class.new do
  include Seeding, FakeCalendar

  def fill
    acting_as(:owner) { Extension.turn_on("focus", consent: %w[ focus ]) }
    open_the_calendar
    acting_as(:owner) { Shift.delete_all; (1..7).each { |day| Shift.create!(weekday: day, start_time: "08:00", end_time: "12:00") } }
    plan = acting_as(:owner) { Focus::Plan.make }
    go("focus.apply", code: plan.code, seal: plan.digest)
    Task.where(code: plan.blocks.map(&:task)).update_all(status: "fechada")
    stays = events.first(1).to_h
    self.bends = ->(answer) { answer.tap { events.merge!(stays) if turns.last[:allowed].include?("delete_event") } }
    2.times { suppress(Run::Warning, Run::Failure) { round } }
    acting_as(:owner) { Extension.find_by!(name: "focus").turn_off }
    @harness_machine.remove
  end
end.new.fill

Current.set(presence: "owner", via: "ui") do
  door, agent, now = DoorSetting.find_by!(door: "docs"), Harness.of("claude-code"), Time.current
  export = Export.write(kind: "goal", subject: Goal.order(:id).first.code)
  24.times do |n|
    at = now - (30 - n).days
    approval = Approval.grant(door, via: "ui", payload: "Relatório da semana #{n}").tap { it.update_columns(created_at: at - 60) }
    entry = EgressEntry.new(purpose: "door.docs", classification: "remote", allowed: true, bytes_out: 900, payload_class: "owner_text", door: "docs", kind: "drive_doc", payload_digest: approval.payload_digest,
      harness: agent, tools: door.tools, approval:, presence: "owner", created_at: at).tap(&:save!)
    Run.create!(kind: "export_send", status: "concluido", presence: "owner", actor_kind: "owner", arguments: { "export" => export.id, "approval" => approval.id }, created_at: at - 5)
    refused = { status: "falhou", message: "O agente disse que não conseguiu.", denials: [ { "tool" => "Bash" } ],
      report: { "message" => "O Drive da Forno & Farinha <b>recusou</b>: veja https://docs.google.com/document/d/relatorio-demo/edit?resourcekey=chave-demo" } }
    Doors::Attempt.create!(door: "docs", kind: "drive_doc", payload_digest: entry.payload_digest, presence: "owner", actor_kind: "owner", harness: agent, approval:, egress_entry: entry, tools: door.tools,
      created_at: at + 40, read_back: {}, **(n == 23 ? refused : { status: "ok", report: {}, denials: [] }))
  end
end
