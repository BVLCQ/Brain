# What Brain refuses to write in an agent's home, before it writes anything (F-09, spec/07 §6). Each refusal has a
# `reason` and the path it is about. Conectar's live job words both for the owner, so the message is never shown.
class Harness::Refused < StandardError
  attr_reader :reason, :path

  def initialize(reason, path: nil)
    @reason, @path = reason.to_sym, path&.to_s
    super([ reason, path ].compact.join(": "))
  end
end
