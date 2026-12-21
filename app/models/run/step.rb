# One step of a run, in its order (E-12): its label, its state and the words beside it: when it failed, the message the
# owner reads; when it had nothing to do, the reason; when it ended with a warning or a question, what he should know;
# when it simply ended, its result. Its writers are Run's domain methods alone, inside the transaction that records the
# run's event (ADR-0001).
class Run::Step < ApplicationRecord
  self.table_name = "run_steps"

  # The states are data, in PT-BR (STYLE.md); the code reads them by name. A step ends in one of the last five: done;
  # failed; skipped (nothing to do, as an extension that is off); warned (it did what it could, and the owner should
  # look, as a routine with no agent); asked (it left a question for him).
  STATES = { pending: "a-fazer", running: "rodando", done: "feito", failed: "falhou", skipped: "pulado", warned: "aviso", asked: "pergunta" }.freeze

  # What the words beside a step may say: the owner reads them on the run's card, so they stay a sentence, never a dump.
  MESSAGE_LIMIT = 500

  belongs_to :run, inverse_of: :steps

  validates :state, inclusion: { in: STATES.values }

  STATES.each { |name, state| define_method(:"#{name}?") { self.state == state } }

  # Whether no process will run this step again: it ended, however it ended. A run takes up its first step that is not.
  def ended?
    done? || failed? || skipped? || warned? || asked?
  end

  def start
    update!(state: STATES[:running], started_at: Time.current, finished_at: nil, message: nil)
  end

  def finish(message: nil)
    update!(state: STATES[:done], message: message&.truncate(MESSAGE_LIMIT), finished_at: Time.current)
  end

  def fail_with(message)
    settle STATES[:failed], message
  end

  def skip_with(message)
    settle STATES[:skipped], message
  end

  def warn_with(message)
    settle STATES[:warned], message
  end

  def ask_with(message)
    settle STATES[:asked], message
  end

  def reset
    update!(state: STATES[:pending], message: nil, started_at: nil, finished_at: nil)
  end

  private
    def settle(state, message)
      update!(state:, message: message.to_s.truncate(MESSAGE_LIMIT), finished_at: Time.current)
    end
end
