# What P6-08's pictures show, over the demo (bin/rails demo:reset): rows alone. No agent, provider or service is reached, the agent is marked
# as connected in its row, the last check is made up, and the folders are the scenario's own: one of a service Brain knows, and one it cannot tell of.
folder = "/tmp/brain-evidencia/Google Drive/Exportações"
[ folder, "/tmp/brain-evidencia/Contadora" ].each { FileUtils.mkpath(it) }
tools = DoorSetting.new(door: "docs").tools

Current.set(presence: "owner", via: "ui") do
  Extension.turn_on("google", consent: %w[ docs ])
  Extension.turn_on("focus", consent: %w[ focus ])
  Extension.turn_on("opportunity_drive", consent: %w[ opportunity_drive ])
  Extension.find_by!(name: "focus").turn_off
  Preference.current.tap { it.export_defaults = it.export_defaults.to_h.merge("backup" => Backup::Settings.new({ "folder" => File.realpath("/tmp/brain-evidencia/Contadora") }).state) }.save!
  agent = Harness.of("claude-code").tap { it.update!(mcp_registered: true) }
  MemorySetup.delete_all
  MemorySetup.create!(mode: "full", providers: { "llm" => "anthropic", "embeddings" => "openai" }, consents: { "llm" => 3.days.ago.iso8601, "embeddings" => 3.days.ago.iso8601 })
  Run.create!(kind: "connection_probe", status: "concluido", presence: "owner", actor_kind: "owner", arguments: { "connection" => "google", "harness" => agent.id })
  Connections::Probe.create!(connection: "google", status: "ok", tools: tools.map { |name| { "name" => name, "inputs" => [] } })

  door = DoorSetting.find_by!(door: "docs")
  approval = Approval.grant(door, via: "ui", payload: "Relatório da semana")
  EgressEntry.record_door_run(door: "docs", kind: "drive_doc", payload_digest: approval.payload_digest, harness: agent, tools:, approval:, bytes_out: 1840)
  [ [ "update.check", "api.github.com", "remote", "none", 0, true ], [ "memory.server", "127.0.0.1", "local", "owner_text", 312, true ],
    [ "memory.llm", "forno-demo.com", "remote", "owner_text", 0, false ] ].each do |purpose, host, classification, payload_class, bytes_out, allowed|
    EgressEntry.create!(purpose:, host:, classification:, payload_class:, bytes_out:, allowed:)
  end
end
