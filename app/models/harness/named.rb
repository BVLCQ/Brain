# What an agent knows Brain by (B-10, P9-03b): `brain3`, and `brain` after the switch from Brain 2. Its own config says it, as the name under which
# the entry that reads this harness's token file is, so an agent the switch left as it was is still reached by the name it has. One that
# has no entry of Brain's yet gets the name of now (Brain::ServerName), unless somebody else's server has it there.
#
# The skill has the same name as the server, since its words tell the agent which one to call.
module Harness::Named
  extend ActiveSupport::Concern

  class_methods do
    # What Brain calls itself now, on this computer.
    def server_name = Brain::ServerName.at(Health::Checks.machine.data_dir)
  end

  def server_name
    now, names = Harness.server_name, Brain::ServerName::NAMES
    states = names.zip(registration.states(names.map { server(url: Harness::Connectable::REMOVAL_URL, name: it) })).to_h

    if (own = states.key(:present) || states.key(:changed)) then own
    else states[now] == :foreign ? names.first : now
    end
  rescue Harness::Refused
    now
  end

  # The state of its entry of a name in a text of its agent's config, whatever address it was registered with; nil when there is none.
  def state_in(text, format, name)
    entry = format.entry(text, name) or return
    url = Array(entry["args"])[2]
    format.state(text, server(url:, name:))
  rescue Harness::Refused => refused
    raise unless refused.reason == :server

    :foreign
  end

  # Whether the skill can go from one name to the other: nothing of it changed by hand, and nobody else's in the folder it goes to.
  def skill_moves?(from:, to:)
    skill(name: from).status != :changed && skill(name: to).then { it.free? && it.status != :changed }
  rescue Brain::Cli::Failure
    false
  end

  def skill_waits?(name) = skill(name:).traces?

  # Written under the new name before it leaves the old one, so a cut leaves the agent with one, or with both.
  def move_skill(from:, to:)
    skill(name: from).move_to(to) if skill_waits?(from)
  rescue Brain::Cli::Failure
    raise Harness::Refused.new(:skill)
  end

  # Hermes mounts a server by its name alone, so one that is somebody else's is never named to it.
  def refuse_foreign_server
    raise Harness::Refused.new(:probe_foreign) if registration.state(server(url: Harness::Connectable::REMOVAL_URL)) == :foreign
  end
end
