# A kind of live job (E-12): its steps in order, and the class of the command that starts its runs (ADR-0003), which
# judges who may start, retry, resume and cancel them (Run). Declared once, with `Run.define`:
#
#   Run.define :import, as: :owner_act do
#     step(:read, idempotent: true) { |run| … }
#     step(:write) { |run| … }
#   end
#
# A step's work is called with its run, under the voice of whoever started it. It raises Run::Failure with a PT-BR
# message the owner can act on; anything else it raises is reported, and the owner reads a generic message. It may end
# as skipped, warned or asked instead (Run::Skipped, Run::Warning, Run::Ask), or return its result in words. A step is
# `idempotent` when running it again after a crash in its middle finds its own work done and does nothing more: only
# then does a resumed run take it up again; otherwise it stops as failed, and the owner decides (Tentar de novo). A step
# an extension owns names it (`owner:`): the run's card says whose it is, the Core's or the extension's.
#
# A kind declared `in_person: true` is started, retried and resumed by the owner in his own session alone, never by an
# agent relaying him: its steps do what only he may do there (Conectar issues a token, AccessToken.issue), and a step runs
# under the voice that started the run, so a retry an agent asked for would otherwise do it in the owner's name.
#
# A kind declared `isolated: true` is a routine (G-05): a failed step is recorded and the run goes on to the next, and it
# ends `concluído` once its last step ran. One declared `voice: :system` runs its steps as the system's own, whoever
# started the round, since they are the app's jobs (a repair, the memory sync), never the starter's acts.
#
# A kind whose runs may not work beside another names it in `alone:`, with the words he reads while one is at work: a
# locale key when what is in the way is another of its kind, or a callable that gets the run's arguments and the run to
# leave out (`but`) and answers the words, or nil when nothing is. Starting, Tentar de novo and Continuar all ask it (Run),
# so the three refuse alike. Without it, its runs may go side by side.
#
# A kind whose agent may read the owner's originals says so, `reads_originals: true`: while one is at work, a note it may have
# before it is not edited (Original::NoteLocks). A new kind that starts an agent is asked of by test/static/run_readers_test.rb.
class Run::Kind
  Step = Data.define(:key, :idempotent, :owner, :work)

  VOICES = %i[ starter system ].freeze

  attr_reader :name, :as, :steps, :alone

  def initialize(name, as:, in_person: false, isolated: false, voice: :starter, alone: nil, reads_originals: false)
    @name, @as, @steps, @in_person, @isolated, @voice, @alone = name.to_s, as.to_s, [], in_person == true, isolated == true, voice.to_sym, alone
    @reads_originals = reads_originals == true
    raise ArgumentError, "#{name}: a run's kind is one of #{Autonomy::Policy::KINDS.join(", ")} (ADR-0003)" unless Autonomy::Policy::KINDS.include?(@as)
    raise ArgumentError, "#{name}: a run's steps speak with its starter's voice or the system's" unless VOICES.include?(@voice)
  end

  def in_person?
    @in_person
  end

  def isolated?
    @isolated
  end

  def reads_originals?
    @reads_originals
  end

  def system_voice?
    @voice == :system
  end

  # What keeps a run with these arguments from going to work now, in the owner's words, or nil.
  def busy(arguments, but: nil)
    case alone
    when nil then nil
    when String then I18n.t(alone) if Run.at_work(name, but:)
    else alone.call(arguments.to_h.with_indifferent_access, but)
    end
  end

  def step(key, idempotent: false, owner: nil, &work)
    raise ArgumentError, "#{name}: step #{key} has no work" unless work
    raise ArgumentError, "#{name}: step #{key} is declared twice" if self[key]

    @steps << Step.new(key: key.to_s, idempotent: idempotent == true, owner: owner.to_s.presence, work:)
  end

  def [](key)
    steps.find { it.key == key.to_s }
  end

  # The extension that owns the step, or nil for the Core's.
  def owner_of(key)
    self[key]&.owner
  end

  def title
    I18n.t("runs.kinds.#{name}.title")
  end

  def label(key)
    I18n.t("runs.kinds.#{name}.steps.#{key}")
  end
end
