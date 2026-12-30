# The agents of this computer in the switch from Brain 2 and in the way back (B-10, P9-03b; spec/09 §4, ADR-0036): in the switch Brain 2's own
# server leaves each agent's config, kept in the journal (Brain2::Aside), and this Brain's takes its name, `brain`; the way back undoes both.
#
# Each agent's file changes in one write, so a cut leaves it before or after, never between; its skill follows, and is found by its folder. What to do
# in each is judged from what its file says at that moment, so either job may be taken up at any point, or given up for the other. An
# agent with something changed by hand, his or ours, is left whole and said. Of a file only Brain 2's own entry is ever kept or told of.
class Brain2::Agents
  OLD, NEW = Brain::ServerName::NAMES
  # An open agent writes its own config: how many times a file that changed under Brain is read again.
  TRIES = 3

  # What is to be done in one agent, or why it is left as it is. Neither when there is nothing to do there.
  Finding = Data.define(:place, :act, :left) do
    def self.of(place, verdict) = new(place:, act: (verdict if verdict.in?(ACTS)), left: (verdict unless verdict.nil? || verdict.in?(ACTS)))

    def takes? = act.in?(%i[ both take ])
    def renames? = act.in?(%i[ both rename ])
  end
  # `both`: Brain 2's entry and Brain's own name. `take` and `give`: Brain 2's entry alone. `skill`: the skill that a cut left behind.
  ACTS = %i[ both rename take give skill ].freeze

  def initialize(folder, computer: Brain2::Computer.new)
    @folder, @computer = folder, computer
  end

  # What the switch would do in each agent now, with nothing written; then the same of the way back, by what was kept.
  def outward = findings { |place, text, format| place.outward(text, format) { mine?(it) } }
  def homeward(aside) = findings(aside) { |place, text, format| place.homeward(text, format, aside.agent(place.path)) }

  # Goes through them. `named` are the files he read of before his yes: another that would change is left for his next one. Answers what was left.
  def pass(aside, named:)
    outward.map do |finding|
      if finding.act.nil? || finding.act == :skill || named.include?(finding.place.path)
        settle(finding) { change(finding.place, aside) }
      else
        finding.with(act: nil, left: :unnamed)
      end
    end.select(&:left)
  end

  # Puts them back. What a file did not let Brain do in one that the switch changed is told apart: the job stops with it, once the others are done.
  def give_back(aside)
    homeward(aside).map { |finding| settle(finding) { return_to(finding.place, aside) } }.select(&:left)
  end

  private
    # Each agent that is on this computer, by the file its servers are in, and those the journal has.
    def places(aside = nil)
      kept = aside ? aside.agents.values.map { [ it["kind"], it["config_dir"] ] } : []
      connected = Harness.order(:id).select { Harness::Agent[it.agent_kind] }.index_by { [ it.agent_kind, it.config_dir.to_s ] }
      [ *Harness::Agent::ALL.keys.map { [ it, "" ] }, *connected.keys, *kept ].uniq.map { |kind, config_dir| Place.new(kind, config_dir, connected[[ kind, config_dir ]]) }
    end

    def findings(aside = nil)
      places(aside).filter_map do |place|
        if !place.there? then Finding.of(place, :gone) if aside&.agent(place.path)&.key?("entry")
        else Finding.of(place, place.registration.reading { |text, format| yield place, text, format })
        end
      rescue Harness::Refused
        Finding.of(place, :unread)
      end
    end

    # The work on one agent, whose file may change meanwhile. A refusal is of this agent alone.
    def settle(finding)
      return finding if finding.act.nil?

      tries = 0
      begin
        Finding.of(finding.place, yield)
      rescue Harness::Refused => refused
        retry if refused.reason == :changed_meanwhile && (tries += 1) < TRIES
        Finding.of(finding.place, refused.reason == :skill ? :skill_stays : :unread)
      end
    end

    # Answers why it was left, or nil. It is judged again on the very text that is changed.
    def change(place, aside)
      found = nil
      place.registration.rewrite do |text, format|
        found = Finding.of(place, place.outward(text, format) { mine?(it) })
        text, entry = format.lift(text, NEW) if found.takes?
        aside.keep_agent(place.path, place.to_h.merge({ "entry" => entry }.compact)) if found.takes? || found.renames?
        found.renames? ? format.rename(text, OLD, NEW) : text
      end
      place.harness.move_skill(from: OLD, to: NEW) if found.renames? || found.act == :skill
      found.left
    end

    def return_to(place, aside)
      found = nil
      place.registration.rewrite do |text, format|
        kept = aside.agent(place.path)
        found = Finding.of(place, place.homeward(text, format, kept))
        text = format.rename(text, NEW, OLD) if found.renames?
        found.act.in?(%i[ both give ]) ? format.give_back(text, NEW, kept["entry"]) : text
      end
      place.harness.move_skill(from: NEW, to: OLD) if found.renames? || found.act == :skill
      found.left
    end

    def mine?(entry)
      said = { command: entry["command"], args: entry["args"], home: (entry["env"]["BRAIN_HOME"] if entry["env"].is_a?(Hash)) }
      Brain2::Import.asking { |importer| importer.registered?(@folder, **said) { |path| @computer.real(path) } }
    end
end
