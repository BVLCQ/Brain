# The allow rules the owner granted a connected agent (D-09, spec/07 §4): kept in the harness's rules file
# (Harness::RulesFile), each born from a `permissao` question Brain recorded from a denied permission, and judged again
# each time it is read. A restricted run (Harness::Restriction) puts them in the agent's allow-list as it starts, so a run
# already going ends with the rules it started with. The event of a grant is the question's answer.
#
# What he consented to he can withdraw, always (#138): one rule on Agentes, or all of them with Desconectar. Withdrawing is
# the safe side, so anyone may; giving stays the owner's, through the gate. Each withdrawal is one event of the harness,
# `harness_rules_withdrawn`, with the rules it took: what no answer from before it grants any more.
module Harness::Permissible
  extend ActiveSupport::Concern

  # A rule the agent holds, in words, and the answer that granted it with its day, or nil when Brain does not know.
  Held = Data.define(:rule, :grant, :question, :granted_on)

  included do
    acts :rules_withdrawn, as: :fact, irreversible: "giving a permission is the owner's, through the gate that says how wide it is: the agent asks again when it is denied"
  end

  def rules_file
    Harness::RulesFile.new(slug:, home: Harness.machine.home)
  end

  # The rules the agent holds, judged; a file changed by hand grants nothing it should not.
  def allow_rules
    rules_file.read
  end

  def held_rules
    grants = rule_grants
    allow_rules.map do |rule|
      # An answer that found the rule there already did not bring it.
      known = grants.fetch(rule, []).then { |events| events.any? { !it.particulars["rule_held"] } ? events : [] }
      event = known.find { it.eventable&.grants?(rule) }
      Held.new(rule:, grant: Question::Grant.new(rule:, kind: agent.kind), question: event&.eventable, granted_on: event&.occurred_on)
    end
  end

  # The same, or nil when its file cannot be read, for a page that says so and shows everything else.
  def readable_rules
    held_rules
  rescue Harness::Refused
    nil
  end

  # Takes one rule back, and answers whether the agent held it. The event first: a refusal of it leaves the file alone.
  def withdraw_rule(rule, prov: nil, source: nil)
    taking_from_the_file { withdraw_rules(allow_rules & [ rule.to_s ], prov:, source:).tap { |held| rules_file.remove(rule) if held } }
  rescue Harness::Refused => refused
    raise Brain::Error::Validation.new(Harness::Kinds.message_for(refused), field: "rule")
  end

  # The answers that granted each rule to this agent since it was last withdrawn, the oldest first, by the rule, from the last
  # one that found it missing: what was granted before that had already gone.
  def rule_grants
    asked = Question.where(run: Run.where("json_extract(arguments, '$.harness') = ?", id).select("'run-' || runs.id"))
    withdrawn = events.where(action: "harness_rules_withdrawn").order(:id).pluck(:id, :particulars).each_with_object({}) { |(event, said), last| said["rules"].each { last[it] = event } }

    Event.where(action: "question_answered", eventable_type: "Question", eventable_id: asked.select(:id)).includes(:eventable).order(:id)
      .select { (rule = it.particulars["rule"]) && it.id > withdrawn.fetch(rule, 0) }.group_by { it.particulars["rule"] }
      .transform_values { |events| events.drop(events.rindex { !it.particulars["rule_held"] } || 0) }
  end

  # A rule a restore set aside may still be there: nothing runs with it, and it comes back only with the Brain that granted it,
  # where Agentes lists it, with Tirar.
  def rules_aside? = rules_file.aside?

  class_methods do
    # The agents that kept what he had allowed them after these events, a Desconectar's or the undo of a Conectar.
    def still_allowed(events)
      events.select { it.action == "harness_disconnected" && it.particulars["kept"] == "rules" }.map { it.particulars["agent"] }.uniq
    end

    # Whether one of these events found the agent's files another Brain's, and left them.
    def left_to_another?(events) = events.any? { it.action == "harness_disconnected" && it.particulars["kept"] == "another" }

    # Whether one of them left what he had made his own there.
    def left_as_his?(events) = events.any? { it.action == "harness_disconnected" && it.particulars["kept"] == "yours" }

    def aside_after?(events) = events.any? { it.action == "harness_disconnected" && it.eventable.rules_aside? }
  end

  private
    # The file goes whole, with any line Brain would not run with. One that will not go and holds no rule allows nothing. What a
    # restore set aside goes first; when it will not, that holds back nothing else, and `rules_aside?` says so.
    def withdraw_every_rule
      refusal_of { rules_file.delete_aside }
      taking_from_the_file do
        withdraw_rules(allow_rules)
        rules_file.delete
      end
    rescue Harness::Refused
      raise if readable_rules != []
    end

    def withdraw_rules(rules, **provenance)
      return false if rules.empty?

      save! if new_record?
      track_event :rules_withdrawn, particulars: { agent: name, rules: }, **provenance
      true
    end

    # The event says a rule was taken only when it was. A refusal rolls it back, and forgets it: it is still on the
    # association, and the harness's next save (Desconectar's own) would write it. Undoing Conectar has a transaction open
    # already, so this one is always its own.
    def taking_from_the_file(&)
      transaction(requires_new: true, &)
    rescue Harness::Refused
      events.reset
      raise
    end
end
