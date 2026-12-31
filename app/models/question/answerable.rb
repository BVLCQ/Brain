# Only the owner answers (D-09; Brain 2's `ask answer`, `question.answered` by=owner and NIGHT_FORBIDDEN): in his
# session, or through an agent relaying his words. An agent alone is sent to his gate, and Auto-sync never answers. An
# answer outside the options is free text (`free`), and so is any answer to a question without options. Retracting the
# answer, the owner's too, is its inverse, while the agent has not applied it.
#
# \"Liberar sempre\" on a `permissao` question born from a recorded denial grants its rule to the agent that was denied
# (spec/07 §4; Question#allow_rule): the rule is judged again and written to the harness's rules file in the answer's own
# transaction, and the event names it, so the retraction takes it back, unless something else had granted it too. How wide
# the rule is, he is told before he answers (Question::Grant).
module Question::Answerable
  extend ActiveSupport::Concern

  included do
    acts :answered, as: :owner_act, undo: ->(event, **provenance) { retract_answer(reason: event.undo_reason, **provenance) }
    acts :answer_retracted, as: :owner_act, undo: ->(event, **provenance) {
      before = event.particulars["before"]
      respond(answer: before["answer"], granting: false, **{ occurred_on: before["answered_on"].to_date }.merge(provenance))
    }
  end

  # `granting: false` is the undo of a retraction: the answer comes back, what it granted does not. An undo passes no gate, and
  # giving a rule needs the one that says how wide it is (#138); the agent asks again when it is denied.
  def respond(answer:, granting: true, prov: nil, source: nil, occurred_on: nil)
    require_owner_gate(:answered, :answer_owner_only)
    refuse_to(:answered, :answer_required, field: :answer) if answer.blank?
    refuse_to(:answered, :not_open, status:) unless pending?
    authorize_answer(answer, granting:)

    transaction do
      free = options.empty? || options.exclude?(answer)
      rule, held = grant_rule(answer) if granting
      update!(status: "respondida", answer:, free:, answered_on: occurred_on || Current.today)
      track_event :answered, particulars: { answer:, free:, rule:, rule_held: held }.compact, prov:, source:, occurred_on:
    end
  end

  def retract_answer(reason:, prov: nil, source: nil, occurred_on: nil)
    require_owner_gate(:answer_retracted, :answer_owner_only)
    refuse_to(:answer_retracted, :reason_required, field: :reason) if reason.blank?
    refuse_retraction
    refuse_open_twin(:answer_retracted)

    transaction do
      plan = retraction
      before = { answer:, free:, answered_on: answered_on.iso8601 }
      update!(status: "aberta", answer: nil, free: false, answered_on: nil)
      revoke_rule(plan.grant.rule) if plan.effect == :taken
      track_event :answer_retracted, particulars: { reason:, before: }, prov:, source:, occurred_on:
    end
  end

  # What answering with `answer` would write, written nowhere, or the refusal.
  def answering(answer:)
    refuse_to(:answered, :answer_required, field: :answer) if answer.blank?
    refuse_to(:answered, :not_open, status:) unless pending?
    authorize_answer(answer)

    Question::Answering.new(text:, answer:, grant: grant_for(answer), effect: :given)
  end

  # What taking the answer back would write, written nowhere, or the refusal.
  def retraction
    refuse_retraction
    grant = grant_in_force

    Question::Answering.new(text:, answer:, grant:, effect: (rule_stays?(grant.rule) ? :kept : :taken if grant))
  end

  # Whether his standing answer is what grants this rule: one that came back by an undo grants nothing.
  def grants?(rule)
    rule.present? && answer == Question::ALLOW_ALWAYS && granted_rule == rule
  end

  # What this answer granted and the agent still holds by it (Question::Grant), or nil: it may have been withdrawn on Agentes,
  # and given again by another answer.
  def grant_in_force
    rule, harness = granted_rule, run_record&.harness
    if harness && grants?(rule) && harness.allow_rules.include?(rule) && harness.rule_grants.fetch(rule, []).any? { it.eventable_id == id }
      Question::Grant.new(rule:, kind: harness.agent.kind)
    end
  end

  # What a standing "liberar sempre" does now: the grant in force, `:gone` when it lets the agent do nothing any more, or
  # `:unread` when the agent's file cannot be read. Nil for any other answer.
  def grant_standing
    grant_in_force || (:gone if status.in?(%w[ respondida aplicada ]) && answer == Question::ALLOW_ALWAYS && allow_rule.present?)
  rescue Harness::Refused
    :unread
  end

  # What this answer lets the agent do from then on (Question::Grant), or nil: most grant nothing.
  def grant_for(answer)
    (rule = rule_for(answer)) && Question::Grant.new(rule:, kind: run_record.harness.agent.kind)
  end

  # What the standing answer grants, and to which agent, as a restore names it (Backup::Restore::Side#rules), or nil.
  def grant
    rule = granted_rule if answer == Question::ALLOW_ALWAYS
    "#{run_record.harness.slug}/#{rule}" if rule && run_record&.harness
  end

  # A permission of the day of the copy that he had taken back since: the system's own step after a restore
  # (Backup::Restore::Closing), nobody else's. The question is closed with it, so it does not ask him again by itself.
  def take_rule_back(source:)
    raise Brain::Error::ForbiddenPresence, I18n.t("autonomy.refusals.nobody", action: "question_answer_retracted") unless Current.voice == "system"

    transaction do
      reason = I18n.t("restores.rule_taken_back")
      before = { answer:, free:, answered_on: answered_on&.iso8601 }
      update!(status: "descartada", answer: nil, free: false, answered_on: nil, drop_reason: reason)
      track_event :answer_retracted, particulars: { reason:, before: }, source:
    end
  end

  private
    # Once applied, the answer stays, and what it granted is taken back on Agentes (#138).
    def refuse_retraction
      refuse_to(:answer_retracted, :rule_applied) if status == "aplicada" && granted_rule
      refuse_to(:answer_retracted, :rule_dropped) if status == "descartada" && granted_rule
      refuse_to(:answer_retracted, :not_answered, status:) unless status == "respondida"
    end

    # The rule this answer grants, or nil: \"liberar sempre\" (Brain 2's word), on a question that has a rule to grant,
    # written to the harness that was denied, and whether the harness had it already. An agent's question, or any other
    # answer, grants nothing.
    def grant_rule(answer)
      if (rule = rule_for(answer))
        file = run_record.harness.rules_file
        held = file.read.include?(rule)
        file.add(rule)
        [ rule, held || nil ]
      end
    end

    # What answering with it asks beyond the class of the act, before anyone is sent to him for a yes: a phone gives an agent no permission
    # (ADR-0035 item 9), and an agent that brings his answer needs the switch of answering, whatever the command, and the one of a
    # permission when it is one, which acts outside Brain (D-14).
    def authorize_answer(answer, granting: true)
      Autonomy::Policy.authorize_carried("questions.answer")
      return unless granting && (Current.from_a_phone? || Current.relaying?) && rule_for(answer)

      raise Brain::Error::ForbiddenPresence, I18n.t("autonomy.refusals.phone") if Current.from_a_phone?
      Autonomy::Policy.authorize_carried(Autonomy::Limits::GRANTS_RULE)
    end

    def rule_for(answer)
      allow_rule if answer == Question::ALLOW_ALWAYS && run_record&.harness
    end

    def revoke_rule(rule)
      run_record&.harness&.rules_file&.remove(rule) if rule.present?
    end

    # The rule the standing answer granted, as its event says.
    def granted_rule
      events.where(action: "question_answered").order(:id).last&.particulars&.dig("rule")
    end

    # Whether the rule outlives this answer: another standing answer of his grants it to this agent too, or no answer was
    # the first to grant it to this agent, which had it from elsewhere. What was withdrawn since counts for nothing.
    def rule_stays?(rule)
      grants = run_record.harness.rule_grants.fetch(rule, [])
      others = grants.map(&:eventable).compact - [ self ]

      others.any? { it.grants?(rule) && it.status.in?(%w[ respondida aplicada ]) } || grants.all? { it.particulars["rule_held"] }
    end
end
