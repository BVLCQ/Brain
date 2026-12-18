# A kind of live job (E-12): its steps in order, and the class of the command that starts its runs (ADR-0003), which
# judges who may start, retry, resume and cancel them (Run). Declared once, with `Run.define`:
#
#   Run.define :import, as: :owner_act do
#     step(:read, idempotent: true) { |run| … }
#     step(:write) { |run| … }
#   end
#
# A step's work is called with its run, under the voice of whoever started it. It raises Run::Failure with a PT-BR
# message the owner can act on; anything else it raises is reported, and the owner reads a generic message. A step is
# `idempotent` when running it again after a crash in its middle finds its own work done and does nothing more: only
# then does a resumed run take it up again; otherwise it stops as failed, and the owner decides (Tentar de novo).
#
# A kind declared `in_person: true` is started, retried and resumed by the owner in his own session alone, never by an
# agent relaying him: its steps do what only he may do there (Conectar issues a token, AccessToken.issue), and a step runs
# under the voice that started the run, so a retry an agent asked for would otherwise do it in the owner's name.
class Run::Kind
  Step = Data.define(:key, :idempotent, :work)

  attr_reader :name, :as, :steps

  def initialize(name, as:, in_person: false)
    @name, @as, @steps, @in_person = name.to_s, as.to_s, [], in_person == true
    raise ArgumentError, "#{name}: a run's kind is one of #{Autonomy::Policy::KINDS.join(", ")} (ADR-0003)" unless Autonomy::Policy::KINDS.include?(@as)
  end

  def in_person?
    @in_person
  end

  def step(key, idempotent: false, &work)
    raise ArgumentError, "#{name}: step #{key} has no work" unless work
    raise ArgumentError, "#{name}: step #{key} is declared twice" if self[key]

    @steps << Step.new(key: key.to_s, idempotent: idempotent == true, work:)
  end

  def [](key)
    steps.find { it.key == key.to_s }
  end

  def title
    I18n.t("runs.kinds.#{name}.title")
  end

  def label(key)
    I18n.t("runs.kinds.#{name}.steps.#{key}")
  end
end
