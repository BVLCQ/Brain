# A demo's Brain for the supervisor's tests: `ruby brain.rb <behaviour> <command>`. It writes what it was told, and, as a server,
# starts a process of its own as Solid Queue does, which takes no notice of TERM, and says both pids.
require "json"
require_relative "../../../../lib/brain/demo/leash"

Brain::Demo::Leash.hold!
behaviour, command = ARGV
data = ENV.fetch("BRAIN_DATA_DIR")
File.write(File.join(data, "told-#{command.tr(":", "-")}.json"), JSON.generate(ENV.to_h))
exit 1 if behaviour == "fails-at-#{command}"
sleep if behaviour == "stalls-at-#{command}"
exit 0 unless command == "server"

tries = File.join(data, "tries")
File.write(tries, "x", mode: "a")
exit 1 if behaviour == "port-taken" && File.size(tries) == 1

trap("TERM") { exit!(0) }
stubborn = fork { trap("TERM", "IGNORE"); sleep }
File.write(File.join(data, "pids"), "#{Process.pid} #{stubborn}")
File.write(File.join(data, "up-#{ENV.fetch("PORT")}"), "")
behaviour == "dies" ? sleep(1) : sleep
