# His phone in an evidence scenario (`"phone": true`; capture.mjs starts it): this checkout's demo behind the phone's own listener, with an
# `https` address in front. It is told what happens at the computer, a word a line, and answers a line of JSON. It serves by itself, since a
# pairing code is good only in the process that made it. No program of anybody's runs: a checkout knows of none (Tailscale::Program).
abort "script/evidence/phone.rb is for a checkout's demo" unless Rails.env.development? && ENV["BRAIN_DATA_DIR"].blank?

require Rails.root.join("test/support/phone_front")
require "puma/server"

NAME = "padaria-demo.rede.example"
Rails.application.config.hosts << NAME
Rails.logger = ActiveSupport::Logger.new(IO::NULL)

listener = TCPServer.new("127.0.0.1", 0)
door = Brain::PhonePort.number = listener.addr[1]
puma = Puma::Server.new(Rails.application, nil, min_threads: 1, max_threads: 5, log_writer: Puma::LogWriter.strings)
puma.binder.ios = [ listener ]
puma.run

front = PhoneFront.new(NAME)
in_person = ->(&act) { Current.set(presence: "owner", via: "ui", &act) }
waiting = -> { Device.waiting or abort("no phone waits") }

abort "a way is on already" if Phone::Way.path.exist?
Extension.find_or_create_by!(name: "tailscale") { it.version = "1.0.0" }.update!(enabled: true)
Phone::Way.path.write({ extension: "tailscale", address: "https://#{NAME}", door: }.to_json)
at_exit { Phone::Way.path.delete if Phone::Way.path.exist? }
front.lead_to door

answer = ->(**said) { $stdout.puts(said.to_json); $stdout.flush }
answer.(origin: "https://#{NAME}", name: NAME, port: front.port)

$stdin.each_line(chomp: true) do |word|
  said = {}
  case word
  when "code" then said[:code] = in_person.call { Device.start_pairing }.pairing_code
  when "let_in" then waiting.call.then { |phone| in_person.call { Current.set(letting_in: phone.id) { phone.let_in(number: phone.number) } } }
  when "refuse" then Device.forget_pairing
  when "take_away" then in_person.call { Device.where(status: "autorizado").find_each(&:take_away) }
  when "off" then front.lead_to(nil)
  when "on" then front.lead_to(door)
  else abort "unknown word: #{word}"
  end
  answer.(**said)
end
