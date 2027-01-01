# A memory server that is not Brain's (P5-14, P-25, P-30; spec/05 §1b), from the address he types to the way back. Three things, in order:
#
# - the address and the key he gives (`problem`): `https`, or `http` on this computer or his own network, with no user, query or fragment;
# - the test (`test`): the provider asks it what it is, whether it takes the key, and whether the bank Brain would keep there has
#   somebody's texts. No text of his goes, and the call is the only one Outbound lets go to an address he has not said yes to (`trying?`);
# - his yes (`use`), to exactly what was tested: the test leaves a signed proof of the address, the key, the bank and the server that was in
#   force then, and one that is another's, or old, is refused. The page's button is only a courtesy; this is what decides.
#
# Leaving that server, for this computer's, for another or for none, waits for nobody: it ends the jobs that send there, and from that write on
# no call of theirs goes (Memory::Sync::Errand, Outbound.record). What was on its way by then may arrive, and is the last. Only going there
# from this computer's waits for a sync at work to stop between two batches (Memory::Sync.taking_over), and is refused with a job at work.
#
# What this computer's server has is set aside in the runtime's file and taken up on the way back, so only what changed goes.
class Memory::OtherServer
  BANK = /\Abrain-[0-9a-f]{12}\z/
  # What an answer may be: one good, the others each with its words (`memory.other_server.answers`).
  ANSWERS = Brain::Extensions::MemoryProvider::SERVER_STATES
  # Seconds the whole test may take.
  PATIENCE = 10
  PROOF_LASTS = 30.minutes
  # What a header takes: no space, no accent.
  KEY = /\A[!-~]{1,4000}\z/
  ADDRESS_MAX = 2_000

  # What goes to it, as the page says before his yes (`configurations.memory.where_result.goes`). Who sends each is in
  # test/static/other_server_sends_test.rb, which a new sender reddens.
  GOES = %w[ texts questions messages opened ].freeze

  Answer = Data.define(:state, :version, :open, :proof) do
    def ok? = state == "ready"
  end

  class << self
    # Why Brain does not take this address, a key of `memory.other_server.refusals.address`, or nil.
    def problem_of(address)
      text = address.to_s.strip
      uri = parse(text)

      if text.empty? then :blank
      elsif text.length > ADDRESS_MAX || text.match?(MemorySetup::CONTROL) then :invalid
      elsif uri&.userinfo then :userinfo
      elsif uri.nil? then text.match?(%r{\Ahttps?://}i) ? :invalid : :scheme
      elsif uri.query || uri.fragment || uri.path.match?(%r{\.\.|//|%2e|\\}i) then :invalid
      elsif !Outbound::Destination.new(uri).transport_allowed? then :https
      end
    end

    # Whether the address is the other's, or under it: the same scheme, host and port, and its path before the rest.
    def under?(url, base)
      url, base = parse(url.to_s), parse(base.to_s)
      url && base && url.userinfo.nil? && origin(url) == origin(base) && (url.path == base.path || url.path.start_with?("#{base.path.delete_suffix("/")}/"))
    end

    # Whether the test at work is of this address: what Outbound asks (Outbound::Policy), and Brain::Extensions of the key.
    def trying?(url) = !!trial && under?(url, trial.url)

    def trial = ActiveSupport::IsolatedExecutionState[:brain_memory_trial]

    # How the server in force answers now. It is asked under the setup's own yes, so the watch may ask it with nobody there.
    def look(setup = MemorySetup.current)
      new(address: setup.server_url, setup:).ask(bank: setup.server_bank, trial: false).state
    end

    # Asks the server in force how it is, and notes it for the pages (Standing). One that is back gets what waited, without the hours a
    # failed try would wait for.
    def watch(decider: Memory::Runtime.new.state.watch["decider"])
      state = Memory::Runtime.new.state
      earlier, answer = state.watch, look
      now = Time.current.iso8601
      trouble = { "other" => answer, "since" => earlier["other"] == answer ? earlier["since"] : now } unless answer == "ready"

      Memory::Condition.note({ "checked_at" => now, "decider" => decider, **trouble.to_h }.compact, state:)
      Memory::Document.wake.then { Memory::Sync.request_later(wait: 0.seconds) } if trouble.nil? && earlier["other"]
    end

    # Why nothing is done to this computer's server now, or nil: the memory is in another.
    def not_here(setup = MemorySetup.current)
      I18n.t("memory.other_server.refusals.not_here", host: setup.server_host) if setup.elsewhere?
    end

    # Back to this computer's server, which is as he left it; `mode` is another than the one it had. What it has is what was set aside, and with
    # that lost nobody knows (Memory::Document.lose_track). Coming back is his in person; off, which only stops the sending, may be his words.
    def leave(mode: nil)
      mode ? Autonomy::Policy.authorize("owner_act", action: "memory_setup_server_left") : MemorySetup.current.refuse_unless_in_person(:server_left)

      runtime = Memory::Runtime.new
      aside = runtime.state.aside
      left = MemorySetup.transaction do
        setup = ActiveRecord::Base.uncached { MemorySetup.current }
        next unless setup.elsewhere?

        end_the_sending
        setup.leave_server(mode:) { take_up(aside, runtime) }
        true
      end
      runtime.state.update(aside: nil, watch: nil) if left
      Memory::Sync.request_later
    end

    # The jobs that send to the server he is leaving, waiting, at work or cut halfway: none is taken up again, against that server or the next.
    def end_the_sending
      Run.where(kind: Memory::Runtime::Kinds::SENDERS, status: Run::STATUSES.values_at(:queued, :running)).find_each(&:cancel)
    end

    # The block that puts the memory there, in one write. From this computer's server, with the memory's jobs and syncs out of the way;
    # from another one's, at once.
    def moving(&)
      return MemorySetup.transaction(&) if Memory.elsewhere?

      Memory::SetupJobs.refuse_when_busy
      Memory::Sync.taking_over { MemorySetup.transaction(&) }
    rescue Memory::Runtime::Lock::Busy
      raise Brain::Error::Validation.new(I18n.t("memory.other_server.refusals.sending"), field: "address")
    end

    private
      def parse(text)
        uri = URI.parse(text)
        uri if uri.is_a?(URI::HTTP) && uri.hostname.present?
      rescue URI::InvalidURIError
        nil
      end

      def origin(uri) = [ uri.scheme, uri.hostname.downcase, uri.port ]

      # A Brain that came since, by a restore or an import, has other records under the same codes.
      def take_up(aside, runtime)
        if aside["documents"].is_a?(Array)
          moment = Time.zone.parse(aside["at"].to_s) || Time.at(0)
          Memory::Document.take_over(aside["documents"], another: Backup::Restore.since?(moment) || Brain2::Import.since?(moment))
        else
          Memory::Document.take_over([])
          Memory::Document.lose_track if runtime.state.image
        end
      end
  end

  attr_reader :url

  # `key` blank keeps the one there is, while the address is the same to the last letter.
  def initialize(address:, key: nil, setup: MemorySetup.current)
    @address, @typed, @setup = address.to_s.strip, key.to_s.strip, setup
    @url = @address.sub(%r{\A[^/]+//[^/]+}) { it.downcase }.delete_suffix("/")
  end

  def problem
    self.class.problem_of(@address) || (:own if own?) || (:key unless key.nil? || KEY.match?(key))
  end

  def destination = Outbound::Destination.new(URI(url))

  def host = destination.host

  # `http` to another computer: whoever is on that network reads what passes.
  def plain? = destination.uri.scheme == "http" && !destination.local?

  # Whether it is the one in force, whose bank is Brain's already.
  def same? = @setup.server_url == url

  def key = @typed.presence || (MemorySetup.server_key if same?)

  # Asks the server, with nobody's text. In person, for the address and the key are his to try.
  def test
    @setup.refuse_unless_in_person(:server_chosen)
    refuse_what_cannot_be

    bank = same? ? @setup.server_bank : "brain-#{SecureRandom.hex(6)}"
    answer = ask(bank:, trial: true)
    answer.ok? ? answer.with(proof: proof_of(bank)) : answer
  end

  # His yes. Everything is judged again: the page may be old, or another tab may have changed the server.
  def use(proof)
    @setup.refuse_unless_in_person(:server_chosen)
    refuse_what_cannot_be

    state = Memory::Runtime.new.state
    self.class.moving do
      bank = bank_proven_by(proof) or refuse(I18n.t("memory.other_server.refusals.untested"))
      kept = same?
      state.update(aside: { at: Time.current.iso8601(6), documents: Memory::Document.order(:id).map { it.attributes.except("id") } }) unless @setup.elsewhere?
      self.class.end_the_sending unless kept
      @setup.move_to(url:, bank:, key:) { Memory::Document.take_over([]) unless kept }
    end
    state.update(watch: nil)
    Memory::Sync.request_later(wait: 0.seconds)
  end

  # An Answer with no proof. `trial` false asks the server in force, by what the setup says of it.
  def ask(bank:, trial:)
    provider = Memory::Provider.of(extension) or refuse(I18n.t("memory.other_server.refusals.extension_off"))
    refuse(I18n.t("memory.other_server.refusals.unsupported")) unless provider.respond_to?(:examine_server)

    found = trying(trial) do
      Brain::Extensions.deadline(PATIENCE) { provider.examine_server(url, bank:, keyed: key.present?, ours: same?, trial:) }
    end
    Answer.new(state: found.state, version: found.version, open: found.open, proof: nil)
  rescue Outbound::TooLarge
    Answer.new(state: "stranger", version: nil, open: false, proof: nil)
  rescue Brain::Extensions::MemoryProvider::Unavailable
    Answer.new(state: "unanswered", version: nil, open: false, proof: nil)
  end

  private
    Trial = Data.define(:url, :key)
    private_constant :Trial

    def trying(trial)
      return yield unless trial

      ActiveSupport::IsolatedExecutionState[:brain_memory_trial] = Trial.new(url:, key:)
      yield
    ensure
      ActiveSupport::IsolatedExecutionState.delete(:brain_memory_trial) if trial
    end

    # The provider that is on, whatever the mode: he may come here with memory off.
    def extension = Memory.extension&.then { Brain::Extensions.registry.memory_provider_of(it) }

    # Brain's own server, by its address: that is the other card.
    def own? = URI(url).then { Outbound::Destination.new(it).local? && it.port == URI(Memory::Runtime.server_url).port }

    def refuse_what_cannot_be
      refuse(I18n.t(problem, scope: "memory.other_server.refusals.address")) if problem
      refuse(I18n.t("memory.other_server.refusals.extension_off")) unless extension
    end

    def refuse(message) = raise(Brain::Error::Validation.new(message, field: "address"))

    def proof_of(bank) = verifier.generate({ "bank" => bank, "seal" => seal(bank) }, expires_in: PROOF_LASTS)

    # The setup is read again: the one this began with may be of before another tab's change.
    def bank_proven_by(proof)
      @setup = ActiveRecord::Base.uncached { MemorySetup.current }
      said = verifier.verified(proof.to_s)
      said["bank"] if said.is_a?(Hash) && ActiveSupport::SecurityUtils.secure_compare(said["seal"].to_s, seal(said["bank"]))
    end

    # The key is in it, so it is a seal and no digest: nobody tries keys against what the page holds. So is his last move, there or back, so
    # a proof serves once: the bank it names has his texts once he used it.
    def seal(bank)
      secret = Rails.application.key_generator.generate_key("memory/other_server", 32)
      OpenSSL::HMAC.hexdigest("SHA256", secret, JSON.generate([ url, key, bank, @setup.server_in_force, last_move, extension&.extension ]))
    end

    def last_move = ActiveRecord::Base.uncached { Event.where(action: %w[ memory_setup_server_chosen memory_setup_server_left ]).maximum(:id) }

    def verifier = Rails.application.message_verifier("memory/other_server")
end
