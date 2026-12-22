# The decider (P5-08, G-08, H-07): asks the provider the owner chose, hosted or local, whether two tasks are the same,
# and reads its yes or no. Two wires, the ones Brain 2 offered for its `decision` slot (providers.py):
#
# - `systemone`, Hindsight's judgement API, at Hindsight's inference cloud and at Typesafe: `POST /v1/systemone` with
#   the model, the state (the two tasks) and one typed question, answered under `answers`;
# - `openai`, OpenAI's chat completions, asked for a JSON object with `answer` and `reason`.
#
# Each call goes through the extension bridge as `memory.decider`, naming the `decider` slot as its secret: the Core
# puts the owner's key in the Authorization header, so this class never holds it (spec/11 R8) and it is never in a
# URL. Only the tasks' codes, titles and people's slugs are sent. A decider that does not answer, refuses the call or
# answers no yes or no raises Unavailable, worded in PT-BR and never with what the server said, which could echo the
# key. The decider does not drive Hindsight's own judgements here: the server's System-1 stays as the setup left it.
#
# The systemone answer's exact shape is pinned by the recorded hosted run (part 2 of P5-08); until then a yes or a no
# is read as a boolean, a word (yes or no, sim or não) or an object with `answer` (or `value`) and `reason`.
#
# The class is written by its full name: a bare `Decider` is the Core's (a person who made a Decision), and an
# extension names none of the Core's constants (test/static/extensions_public_api_test.rb).
class Hindsight::Decider
  EXTENSION = "hindsight"
  PURPOSE = "memory.decider"
  SECRET = "decider"

  # The local decider (P5-08 part 2) is Hindsight's own model on MLX, on this machine: the systemone wire, at the
  # loopback address the Core puts in the Slot, with the key the Core keeps for it.
  WIRES = { "hindsight" => "systemone", "typesafe" => "systemone", "openai" => "openai", "local" => "systemone" }.freeze
  PATHS = { "systemone" => "/v1/systemone", "openai" => "/chat/completions" }.freeze

  # The kind of a typed yes-or-no question on the systemone wire, as Brain 2's decider asked it (decider.py).
  QUESTION_TYPE = "noul"

  YES = %w[ yes sim true ].freeze
  NO = %w[ no não nao false ].freeze

  Verdict = Brain::Extensions::MemoryProvider::Verdict
  Unavailable = Brain::Extensions::MemoryProvider::Unavailable

  def decide(question)
    slot = question.slot
    wire = WIRES.fetch(slot.provider) { raise Unavailable, I18n.t("hindsight.decider.wire_unknown", provider: slot.provider) }
    answer, reason, usage = wire == "openai" ? ask_openai(question) : ask_systemone(question)

    Verdict.new(answer:, reason:, provider: slot.provider, model: slot.model, **tokens_of(usage))
  end

  private
    def ask_systemone(question)
      answers = post(question, "systemone",
        model: question.slot.model, state: state_of(question),
        questions: { question.kind => { type: QUESTION_TYPE, instructions: I18n.t(question.kind, scope: "hindsight.decider.questions") } })

      answer, reason = read(field(answers, "answers", question.kind))
      [ answer, reason, field(answers, "usage") ]
    end

    def ask_openai(question)
      completion = post(question, "openai",
        model: question.slot.model, response_format: { type: "json_object" },
        messages: [
          { role: "system", content: "#{I18n.t(question.kind, scope: "hindsight.decider.questions")} #{I18n.t("hindsight.decider.json_answer")}" },
          { role: "user", content: state_of(question) }
        ])

      answer, reason = read(JSON.parse(field(completion, "choices", 0, "message", "content").to_s))
      [ answer, reason, field(completion, "usage") ]
    rescue JSON::ParserError
      raise Unavailable, I18n.t("hindsight.decider.malformed")
    end

    # The tokens the wire gave (P5-09b): OpenAI names them prompt and completion; the systemone shape is not
    # pinned yet, so both spellings are read. A block is usage only when both sides are non-negative integers
    # and at least one counted something — a zero-zero, a one-sided or an unusable block is a wire that
    # vouches for nothing readable, and answers none: a guessed zero would price the call free.
    def tokens_of(usage)
      input = usage.is_a?(Hash) ? usage["prompt_tokens"] || usage["input_tokens"] : nil
      output = usage.is_a?(Hash) ? usage["completion_tokens"] || usage["output_tokens"] : nil
      return {} unless count?(input) && count?(output) && (input.positive? || output.positive?)

      { input_tokens: input, output_tokens: output }
    end

    def count?(value)
      value.is_a?(Integer) && value >= 0
    end

    # The two tasks, one line each: code, title and people.
    def state_of(question)
      question.subjects.map do |subject|
        I18n.t("hindsight.decider.task", code: subject.code, title: subject.title,
          people: subject.people.join(", ").presence || I18n.t("hindsight.decider.nobody"))
      end.join("\n")
    end

    def post(question, wire, body)
      response = Brain::Extensions.request(EXTENSION, PURPOSE, "#{question.slot.base_url.to_s.delete_suffix("/")}#{PATHS.fetch(wire)}",
        payload_class: "owner_text", method: :post, body: JSON.generate(body),
        headers: { "Content-Type" => "application/json", "Accept" => "application/json" }, secret: SECRET)

      status = response.code.to_i
      raise Unavailable, I18n.t("hindsight.decider.failed", status:) unless status.between?(200, 299)

      JSON.parse(response.body.to_s)
    rescue *Hindsight::Client::NETWORK_ERRORS => error
      raise Unavailable, I18n.t("hindsight.decider.unavailable", reason: error.class.name)
    rescue JSON::ParserError
      raise Unavailable, I18n.t("hindsight.decider.malformed")
    end

    def field(json, *path)
      json.dig(*path) if json.is_a?(Hash)
    rescue TypeError
      nil
    end

    def read(answer)
      word, reason = answer.is_a?(Hash) ? [ answer["answer"] || answer["value"], answer["reason"] ] : [ answer, nil ]

      case word.is_a?(Array) || word.is_a?(Hash) ? nil : word.to_s.strip.downcase
      when *YES then [ "yes", reason&.to_s ]
      when *NO then [ "no", reason&.to_s ]
      else raise Unavailable, I18n.t("hindsight.decider.malformed")
      end
    end
end
