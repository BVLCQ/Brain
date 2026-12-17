# One step of a run, in its order (E-12): its label, its state and, when it failed, the message the owner reads. Its
# writers are Run's domain methods alone, inside the transaction that records the run's event (ADR-0001).
class Run::Step < ApplicationRecord
  self.table_name = "run_steps"

  # The states are data, in PT-BR (STYLE.md); the code reads them by name.
  STATES = { pending: "a-fazer", running: "rodando", done: "feito", failed: "falhou" }.freeze

  # What a failure may say: the owner reads it on the run's card, so it stays a sentence, never a dump.
  MESSAGE_LIMIT = 500

  belongs_to :run, inverse_of: :steps

  validates :state, inclusion: { in: STATES.values }

  STATES.each { |name, state| define_method(:"#{name}?") { self.state == state } }

  def start
    update!(state: STATES[:running], started_at: Time.current, finished_at: nil, message: nil)
  end

  def finish
    update!(state: STATES[:done], finished_at: Time.current)
  end

  def fail_with(message)
    update!(state: STATES[:failed], message: message.to_s.truncate(MESSAGE_LIMIT), finished_at: Time.current)
  end

  def reset
    update!(state: STATES[:pending], message: nil, started_at: nil, finished_at: nil)
  end
end
