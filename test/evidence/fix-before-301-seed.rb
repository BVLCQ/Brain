# After `bin/rails demo:reset`: the memory on, its server stopped when the watch last looked, and three lines of the register. Nothing is
# started or asked: the note and the lines are written here. `bin/rails runner test/evidence/fix-before-301-seed.rb`
Current.set(presence: "owner", via: "ui") { Extension.turn_on("hindsight") }
Memory::Runtime.new.state.update(watch: { "checked_at" => Time.current.iso8601, "problem" => "server_stopped", "repair" => "start_server" })
[ [ "memory.server", "127.0.0.1", "local", "owner_text", 312, true ], [ "update.check", "api.github.com", "remote", "none", 0, true ],
  [ "memory.llm", "forno-demo.com", "remote", "owner_text", 0, false ] ].each do |purpose, host, classification, payload_class, bytes_out, allowed|
  EgressEntry.create!(purpose:, host:, classification:, payload_class:, bytes_out:, allowed:)
end
