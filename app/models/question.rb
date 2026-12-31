# A question an agent puts to the owner (`ASK-0012`; Brain 2's `brain ask`, D-09): an ambiguous identity, a person
# with no record, a doubtful classification, a denied permission. The agent asks instead of leaving the doubt in a log;
# the owner answers in Revisão; the agent applies the answer and says how. Asking is a fact, so an agent names its
# source (C-05). Auto-sync may ask, and never answers.
#
#   aberta → respondida → aplicada, or descartada (from aberta or respondida)
#
# Each question carries its dialog thread (QuestionMessage): the agent asks for more context, the owner answers back.
class Question < ApplicationRecord
  include Codeable, Eventable, Refusable
  include Answerable, Threaded

  self.code_prefix = "ASK"

  # Brain 2's schema.QUESTION_KINDS.
  KINDS = %w[ identidade classificacao permissao confirmacao outro ].freeze
  STATUSES = %w[ aberta respondida aplicada descartada ].freeze

  # What an agent may not plant in a question (Brain 2 #221): a permission question is born from a recorded denial,
  # never from the agent's own options.
  ALLOW_CONTEXT = "allow:"
  ALLOW_ALWAYS = "liberar sempre"
  ALLOW_NEVER = "não liberar"
  # The run a question belongs to (`run-<id>`, a Run of Brain's that started the agent), and the page of that run.
  RUN = /\Arun-(\d+)\z/
  RUN_MAX = 100
  # What an answer or a `how` may hold.
  TEXT_MAX = 2_000

  facts :asked
  owner_acts :dropped, :reopened
  # Facts to the autonomy policy: an agent alone drops and reopens, and only an unattended run may not (owner_acts).
  acts :asked, as: :fact, undo: ->(event, **provenance) { drop(reason: event.undo_reason, **provenance) }
  acts :applied, as: :fact, irreversible: "it records what was done with the answer: each change it made has its own inverse"
  acts :dropped, as: :fact, opposite: :reopened, undo: ->(event, **provenance) { reopen(reason: event.undo_reason, **provenance) }
  acts :reopened, as: :fact, opposite: :dropped, undo: ->(event, **provenance) {
    drop(reason: event.particulars.dig("before", "drop_reason").presence || event.undo_reason, **provenance)
  }
  brain2_words({ v2_question_dropped: :dropped, v2_question_asked: "asking is the agent's work",
    v2_question_answered: "the status holds it: an answered question is applied, never dropped", v2_question_applied: "the agent's own work" })

  validates :text, :asked_on, :dedupe_key, presence: true
  validates :kind, inclusion: { in: KINDS }
  validates :status, inclusion: { in: STATUSES }

  scope :pending, -> { where(status: "aberta") }
  scope :answered, -> { where(status: "respondida") }

  # Set on the question `ask` just recorded; not on the open one it found.
  attr_writer :newly_asked

  class << self
    # Brain 2's `ask add`. Asking again with the same text (folded: no accents, any case and spacing) and the same
    # context (in any order, codes in any form) returns the open question, and records nothing: `newly_asked?` tells
    # which (Brain 2's `created`). Only an agent asks: the agent, Auto-sync or the system. `run` is the run of Brain's the
    # agent belongs to (`run-<id>`), as the prompt told it, so a later answer can resume its session.
    def ask(text:, options: [], context: [], kind: "outro", run: Current.run, prov: nil, source: nil, occurred_on: nil)
      raise refusal(:asked, :agent_asks) if Current.owner_voice?
      raise refusal(:asked, :kind_invalid, field: :kind, value: kind, kinds: KINDS.join(", ")) unless kind.in?(KINDS)
      options, context = Array(options), Array(context).map { Codes.parse(it) || it.to_s.strip }.compact_blank
      raise refusal(:asked, :options_invalid, field: :options) unless options.all? { it.is_a?(String) && it.present? }
      options, context = options - [ ALLOW_ALWAYS ], context.reject { it.start_with?(ALLOW_CONTEXT) } if Current.agent_voice?
      raise refusal(:asked, :run_invalid, field: :run, value: run.to_s.first(40)) if run.present? && !(run.to_s.length <= RUN_MAX && !run.to_s.match?(UNPRINTABLE))
      dedupe_key = dedupe_key_for(text, context)

      transaction do
        pending.find_by(dedupe_key:) || begin
          refuse_dropped_again(dedupe_key)
          question = create!(text:, options:, context:, kind:, run:, dedupe_key:, asked_on: occurred_on || Current.today)
          event = question.track_event :asked, prov:, source:, occurred_on:, particulars: { after: question.state }
          question.tap { it.update!(prov: event.prov, source: event.source) }.tap { it.newly_asked = true }
        end
      end
    end

    # A question he dropped is not asked again in the same words about the same things (D-11). Another context is another one.
    def refuse_dropped_again(dedupe_key)
      return unless Current.agent_voice?

      dropped = where(dedupe_key:, status: "descartada").order(id: :desc)
        .find { |question| question.events.where(action: %w[ question_dropped v2_question_dropped ]).order(:id).last&.by_owner? }
      refuse_over_owner(:asked, :ended_by_owner, code: dropped.code) if dropped
    end

    # Brain 2's schema.question_key: the folded text and the sorted context.
    def dedupe_key_for(text, context)
      Digest::SHA256.hexdigest([ Folding.fold(text), context.map(&:to_s).sort ].to_json)
    end

    # A permission the agent was denied in a run Brain started becomes a question of kind `permissao` (D-09, spec/07 §4),
    # asked by the system: the rule derived from the denial in its context (`allow:<rule>`), so the owner's "liberar
    # sempre" can grant it; a denial that writes to the outside world, or whose rule Brain would refuse, is told, not
    # offered. The same denial twice is one question (the open one is returned). Answers the questions recorded.
    def record_denials(denials, run:)
      Current.set(presence: "system", actor_kind: nil, actor_name: nil, quote: nil, lent_voice: nil, caller_voice: nil) do
        denials.map do |denial|
          if (rule = granted_rule_of(denial))
            ask(text: I18n.t("questions.denials.text", tool: denial.tool, detail: denial.detail.presence || I18n.t("questions.denials.no_detail")),
              options: [ ALLOW_ALWAYS, ALLOW_NEVER ], context: [ "#{ALLOW_CONTEXT}#{rule}" ], kind: "permissao", run: run.code, prov: "observado", source: run.code)
          else
            ask(text: I18n.t("questions.denials.refused", tool: denial.tool), options: [ "entendi" ], kind: "permissao", run: run.code, prov: "observado", source: run.code)
          end
        end
      end
    end

    # The rule a denial would grant, judged: nil when none can be derived or Brain would refuse it.
    def granted_rule_of(denial)
      rule = Harness::AllowRule.from_denial(denial.tool, command: denial.detail)
      Harness::AllowRule.judge(rule) if rule
    rescue Harness::Refused
      nil
    end

    # Control characters, the line and paragraph separators, and the bidirectional marks, in a run's id.
    UNPRINTABLE = /[[:cntrl:]\u0085\u2028\u2029\u200e\u200f\u202a-\u202e\u2066-\u2069]/
  end

  def pending?
    status == "aberta"
  end

  def newly_asked?
    @newly_asked == true
  end

  # The agent records what it did with the answer (Brain 2's `ask applied`): only an agent, Auto-sync included, and
  # only once the owner answered. It is the record of what was done; each change it made has its own inverse.
  def apply(how:, prov: nil, source: nil, occurred_on: nil)
    refuse_to(:applied, :apply_agent_only) if Current.owner_voice?
    refuse_to(:applied, :how_required, field: :how) if how.blank?
    refuse_to(:applied, :not_answered, status:) unless status == "respondida"

    transaction do
      update!(status: "aplicada", how:)
      track_event :applied, particulars: { how: }, prov:, source:, occurred_on:
    end
  end

  # Brain 2's `ask drop`: anyone present, with a reason; never Auto-sync (it needs the owner present).
  def drop(reason:, prov: nil, source: nil, occurred_on: nil)
    refuse_to(:dropped, :reason_required, field: :reason) if reason.blank?
    refuse_to(:dropped, :already_closed, status:) unless status.in?(%w[ aberta respondida ])
    refuse_over_owner(:dropped, :answered_by_owner) if status == "respondida" && Current.agent_voice?

    transaction do
      before = status
      update!(status: "descartada", drop_reason: reason)
      track_event :dropped, particulars: { reason:, before: { status: before } }, prov:, source:, occurred_on:
    end
  end

  # The inverse of drop: the question comes back as it was, answered or open.
  def reopen(reason:, prov: nil, source: nil, occurred_on: nil)
    refuse_to(:reopened, :reason_required, field: :reason) if reason.blank?
    refuse_to(:reopened, :not_dropped) unless status == "descartada"
    after = answer.nil? ? "aberta" : "respondida"
    refuse_open_twin(:reopened) if after == "aberta"

    transaction do
      before = { status:, drop_reason: }
      update!(status: after, drop_reason: nil)
      track_event :reopened, particulars: { reason:, before: }, prov:, source:, occurred_on:
    end
  end

  # The question as a Revisão item (E-09, spec/04 §5): answered one by one, never in a batch.
  def review_item
    why = Gate::Line.say("questions.review.why", context: Gate::Line.join(context.map { Gate::Line.id(it) })) if context.any?
    ReviewQueue::Item.new(kind: "ask", code:, title: Gate::Line.theirs(text), why:, effect: nil, prov:, source:, occurred_on: asked_on,
      batch_acceptable: false, door: false, record: self)
  end

  # An option as he picks it: Brain's own when it is one of the two Brain gives a denied permission; the agent's in any
  # other question, and any other option.
  def option_line(option)
    options.include?(ALLOW_ALWAYS) && option.in?([ ALLOW_ALWAYS, ALLOW_NEVER ]) ? Gate::Line.ours(option) : Gate::Line.theirs(option)
  end

  # What the events record as the question's state.
  def state
    { text:, kind:, options:, context:, run: }.compact_blank
  end

  # The run of Brain's the question belongs to (`run-<id>`), or nil: a question asked in the owner's own session with an
  # agent, or one whose run is gone, has none.
  def run_record
    Run.find_by(id: run.to_s[RUN, 1]) if run.to_s.match?(RUN)
  end

  # The live jobs that resumed this question (Harness::Kinds), newest first.
  def resume_runs
    Run.where(kind: "question_resume").where("json_extract(arguments, '$.question') = ?", code).order(id: :desc)
  end

  # Whether \"Responder e retomar\" can resume the agent (spec/07 §4, the P0-06 matrix): the question's run is one of
  # Brain's whose agent gave a session, and that agent is connected and can be restricted. Anything else keeps the step-0
  # outcome: the agent applies the answer on its next round. So does a question of a round that read others' text.
  def resumable?
    !from_reading? && (record = run_record) && record.session.present? && (agent = record.harness) && agent.connected? && agent.agent.restrictable?
  end

  # Whether a round that read by his connectors asked it (AutoSync::Connectors): by the run it names, and by the round whose token asked,
  # since the agent writes the first. The session, or the question itself, may hold an order somebody else wrote, and a resume has the
  # agent's own token, which may relay him, and his allow rules (ADR-0019 item 45).
  def from_reading?
    asked_by = events.where(action: "question_asked").order(:id).pick(:actor_name).to_s[/\brun-(\d+)\z/, 1]
    [ run_record, (Run.find_by(id: asked_by) if asked_by) ].compact.any? { it.connectors.any? }
  end

  # What keeps the agent's session from being resumed now, in words, or nil: a resume of it at work, whatever the question.
  def self.busy_session(session, but: nil)
    I18n.t("questions.refusals.resuming") if Run.where("json_extract(arguments, '$.session') = ?", session).at_work("question_resume", but:)
  end

  # The refusal `resume` raises when the question cannot be resumed, in the owner's words.
  def refuse_resumable(verb)
    refuse_to(verb, :not_resumable, status:) unless status.in?(%w[ aberta respondida ])
    refuse_to(verb, :from_reading) if from_reading?
    refuse_to(verb, :no_session) unless resumable?
  end

  # The rule a \"liberar sempre\" answer grants (spec/07 §4): only a `permissao` question born from a recorded denial has
  # one, the `allow:` entry of its context. Question.ask drops that entry from every agent's and Auto-sync's asking, so
  # only the system's own asking (Question.record_denials) leaves it there. Judged again here, and again where it is
  # written.
  def allow_rule
    if kind == "permissao" && (entry = context.find { it.start_with?(ALLOW_CONTEXT) })
      Harness::AllowRule.judge(entry.delete_prefix(ALLOW_CONTEXT))
    end
  rescue Harness::Refused
    nil
  end

  # \"Responder e retomar\" (spec/04 §5, the owner's pick L of `pergunta`): answers an open question with `answer` (through
  # the owner's gate, as questions.answer does; \"liberar sempre\" on a permission question grants its rule), or resumes a
  # `respondida` one with the answer it has, and starts the live job that resumes the agent's session under Brain's
  # restriction (Harness::Session), with a prompt naming the question and the answer. The owner, in person or relayed;
  # never an agent alone, never Auto-sync. Answers the run. The prompt is built in the step (Harness::Kinds), never kept
  # on the run: the owner's answer lives on the question alone.
  def resume(answer: nil, url:, prov: nil, source: nil)
    transaction do
      plan = resumption(answer:)
      respond(answer: plan.answer, prov:, source:) unless plan.stored
      Run.start(:question_resume, arguments: { question: code, harness: plan.harness, session: plan.session, url: }, prov:, source:)
    end
  end

  # What resuming with `answer` would do, written nowhere (Question::Resumption), or the refusal, before the owner is asked:
  # first of who may not.
  # A question that already has its answer resumes with that one, whatever is given.
  def resumption(answer: nil)
    require_owner_gate(:answered, :answer_owner_only)
    refuse_resumable(:answered)
    refuse_to(:answered, :answer_required, field: :answer) if pending? && answer.blank?
    authorize_answer(answer) if pending?
    Run.refuse_beside_another(Run.kinds.fetch("question_resume"), { session: run_record.session })
    answer = self.answer unless pending?
    harness = run_record.harness

    Question::Resumption.new(text:, answer:, stored: !pending?, standing: grant_standing.then { it if it.is_a?(Symbol) }, grant: (grant_for(answer) if pending?),
      kind: harness.agent.kind, harness: harness.id, session: run_record.session)
  end

  # What the resumed agent is told (PT-BR, as the prompts it reads): the run's id, the question and the owner's answer,
  # and the loop's rule that it applies and records how, and never answers in the owner's place.
  def resume_prompt(run:)
    I18n.t("questions.resume.prompt", run:, code:, answer:, question: AgentText.new(text, tags: {}).line)
  end

  private
    # One open question per text and context: one coming back to aberta must not meet its twin there.
    def refuse_open_twin(verb)
      if (twin = self.class.pending.where.not(id:).find_by(dedupe_key:))
        refuse_to(verb, :open_twin, other: twin.code)
      end
    end
end
