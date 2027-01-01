# Changing how memory runs (spec/05 §3): the mode, a provider per slot, a custom provider's endpoint and model, the
# models per operation and the slots' keys, as one owner act. The owner (or an agent relaying his words) is present,
# or nothing is read or written; an agent alone or an unattended run is refused (class 3, ADR-0003).
#
# Choosing a cloud provider is the consent (P-10): there is nothing to type. For each slot whose calls would leave the
# machine for a provider or host it has no consent for, the consent is recorded first (`memory_setup_consented`, with
# the slot, the provider and the hosts), and only then is the setup saved; a refusal saves nothing, and a failure
# anywhere undoes it all, consent included. A slot that turns local again loses its consent.
#
# The hosted decider keeps the owner's typed consent (spec/05 §3: P-10 covers the memory mode's slots only): choosing
# it, or switching it to another provider, needs `consent: "ok"` (relayed, the owner's own quoted "ok"), recorded with
# `typed: true`; anything else saves and records nothing. The local decider runs on MLX, so a machine without Apple
# Silicon is refused it, and so is every machine while the decider's lock pins no package (Memory::Runtime::Mlx.pinned?):
# Brain installs nothing it has not pinned. Chosen, it is installed by its live job, which Saúde offers.
#
# Local embeddings are refused where LM Studio does not run (MemorySetup.unsupported, P5-12), however they are asked for: by name,
# or by a mode that would run them. A Brain restored there with them keeps them, and may change anything else meanwhile.
#
# Switching a slot's provider, or a custom endpoint's host, clears the slot's key unless a new one comes with the
# change, so a key never reaches another vendor. Full mode needs the LLM slot's own key, and only that one: an
# embeddings, reranker or decider key does not open it.
module MemorySetup::Configurable
  extend ActiveSupport::Concern

  CHOSEN = %w[ mode providers base_urls slot_models models mental_models ].freeze
  # What a restore keeps of it (Backup::Restore::Side).
  KEPT = [ *CHOSEN, "consents" ].freeze
  CHOICE = %w[ provider base_url model key ].freeze

  # The slots whose cloud provider needs the owner's typed consent, and the word he types (Approval::WORDS' first).
  TYPED_CONSENT = %w[ decider ].freeze
  CONSENT_WORD = "ok"

  included do
    acts :consented, as: :owner_act, irreversible: "what was sent cannot be called back; choosing a local provider stops it"
    acts :changed, as: :owner_act, irreversible: "the previous vendor's key is cleared, so going back takes the key again"
  end

  # `mode` left out stays, and is no choice of one (`mode_chosen?`). `slots` maps a slot (`llm`, `embeddings`, `reranker`, `decider`) to its choice: `provider`; for a custom one its
  # `base_url`; `model`; and `key`, which replaces the slot's key (blank keeps it). `models` replaces the models per
  # operation; left out, they stay, unless the LLM's provider changes. `consent` is what the owner typed to consent to a
  # hosted decider. `mental_models` turns the mental models on or off (P5-07, Brain 2's `mental_models = true`): full
  # mode only, since every refresh spends the LLM's key; left out, it stays, and leaving full mode turns it off. Returns
  # the setup.
  def configure(mode: nil, slots: {}, models: nil, consent: nil, mental_models: nil)
    Autonomy::Policy.authorize("owner_act", action: "memory_setup_changed")

    choices = choices_from(slots)
    if elsewhere?
      return Memory::OtherServer.leave(mode: "none").then { reload } if mode.to_s == "none" && choices.empty?

      refuse_elsewhere(mode, choices, models, mental_models)
    end
    was_local_decider = provider_of("decider") == "local"
    target = target_of(mode || self.mode, choices, models)
    by_default = mode.nil? && target.mode == "none" && !mode_chosen?
    switched = MemorySetup::Catalog.slots.select { switched?(target, it) }
    keys = choices.transform_values { it["key"].to_s.strip }.compact_blank

    refuse_unsupported_embeddings(target, choices)
    refuse_mental_models_outside_full(target, mental_models)
    target.mental_models = target.mode == "full" && (mental_models.nil? ? self.mental_models : mental_models == true)
    refuse_invalid(target)
    refuse_unsafe(target, keys)
    refuse_full_without_llm_key(target, keys, switched) unless mental_models == false && mode.nil? && slots.empty?
    refuse_local_decider(target) unless restored_local_decider?(choices)
    refuse_untyped_consent(target, switched, consent)

    transaction do
      save! if new_record?
      before = summary
      consents = consent_to(target, switched)
      cleared = replace_keys(switched, keys)
      update!(target.attributes.slice(*CHOSEN).merge("consents" => consents))
      track_event :changed, particulars: { before:, after: summary, keys_set: keys.keys.sort, keys_cleared: cleared, mode_by_default: by_default || nil }.compact
    end

    stop_local_decider_server(was_local_decider)

    self
  end

  # Whether the mode is his. Where the start is `none` (MemorySetup.starting_mode), a provider or a key saved before any mode leaves it
  # there, and that `none` is not "no memory, as he chose": each such change says so in its event, until one that brings a mode.
  def mode_chosen?
    persisted? && (mode != "none" || !events.where(action: "memory_setup_changed").order(:id).last&.particulars&.key?("mode_by_default"))
  end

  # As it stands in the Brain that left, with its keys as they are stored, encrypted: one never meets another provider. The
  # system's own step after a restore (Backup::Restore::Closing), nobody else's.
  def keep(chosen, keys:, source:)
    raise Brain::Error::ForbiddenPresence, I18n.t("autonomy.refusals.nobody", action: "memory_setup_changed") unless Current.voice == "system"

    was_local_decider = provider_of("decider") == "local"
    transaction do
      before = summary
      update!(chosen)
      Credential.where("key LIKE 'memory.%'").delete_all
      Credential.insert_stored(keys)
      track_event :changed, source:, particulars: { before:, after: summary }
    end

    # A restore that leaves the local decider stops its server too, as the owner's act does (P5-10c, ADR-0028);
    # a stop a memory/decider job keeps out is a skip, never a failed restore: Saúde offers it after.
    begin
      stop_local_decider_server(was_local_decider)
    rescue Brain::Error::Validation
      nil
    end
  end

  private
    # The server of a local decider the owner turned off, or replaced, keeps running until someone stops it — it
    # holds its lock for its whole life. The new choice is persisted, so the stop never undoes it, whatever it
    # does; the run's words say the way back (starting the decider again). The system signals: the owner's act was
    # the choice (P5-10c, ADR-0028). A decider/memory job under way leaves the still-running server for Saúde,
    # which offers the stop, and says so here, where the owner acted.
    def stop_local_decider_server(was_local)
      return unless was_local && !(runs?("decider") && provider_of("decider") == "local")

      Memory::SetupJobs.stop_decider
    end

    def choices_from(slots)
      Hash(slots).to_h do |slot, choice|
        slot = slot.to_s
        refuse_change :slots, I18n.t("memory_setup.refusals.slot_unknown", slot:) unless MemorySetup::Catalog.slots.include?(slot)

        [ slot, choice.to_h.stringify_keys.slice(*CHOICE) ]
      end
    end

    # The mode, the LLM and what makes the vectors are the other server's (Elsewhere); the decider is Brain's own. Turning memory off is
    # the one mode he may ask for there: it leaves that server, so nothing is on its way to it when he turns memory on again.
    def refuse_elsewhere(mode, choices, models, mental_models)
      if mode || models || !mental_models.nil? || (choices.keys - TYPED_CONSENT).any?
        refuse_change :mode, Memory::OtherServer.not_here(self)
      end
    end

    # The setup as it would be, unsaved: the record the checks read before anything is written.
    def target_of(mode, choices, models)
      self.class.new(attributes.slice(*CHOSEN).merge("mode" => mode.to_s)).tap do |target|
        choices.each { |slot, choice| choose(target, slot, choice) }
        target.models = models.to_h.stringify_keys if models
        target.models = {} if models.nil? && target.provider_of("llm") != provider_of("llm")
        target.models = target.models.merge("default" => choices.dig("llm", "model")) if choices.dig("llm", "model")
      end
    end

    def choose(target, slot, choice)
      provider = choice.fetch("provider", target.provider_of(slot)).to_s
      custom = MemorySetup::Catalog.vendor(slot, provider)&.custom?

      target.providers = target.providers.merge(slot => provider)
      # An endpoint named for a vendor's provider stays, so the check refuses it rather than dropping it unseen.
      if custom || choice["base_url"].present?
        target.base_urls = target.base_urls.merge(slot => choice.fetch("base_url", target.base_urls[slot]))
      else
        target.base_urls = target.base_urls.except(slot)
      end
      target.slot_models = target.slot_models.merge(slot => slot_model(slot, provider, choice)).compact_blank unless slot == "llm"
    end

    # The model the owner names, or the one the slot had while it keeps its provider: another vendor's never carries over.
    def slot_model(slot, provider, choice)
      if choice.key?("model")
        choice["model"]
      elsif provider == provider_of(slot)
        slot_models[slot]
      end
    end

    def switched?(target, slot)
      [ target.provider_of(slot), target.hosts_of(slot) ] != [ provider_of(slot), hosts_of(slot) ]
    end

    def refuse_unsupported_embeddings(target, choices)
      return if elsewhere?

      asked = choices.dig("embeddings", "provider")
      as_it_was = unsupported && target.mode == mode && asked.nil?
      problem = MemorySetup.unsupported("embeddings", asked) || (target.unsupported unless as_it_was)

      refuse_change :providers, problem if problem
    end

    def refuse_mental_models_outside_full(target, mental_models)
      if mental_models == true && target.mode != "full"
        refuse_change :mental_models, I18n.t("memory_setup.refusals.mental_models_full_only")
      end
    end

    def refuse_invalid(target)
      unless target.valid?
        error = target.errors.first
        refuse_change error.attribute, error.message
      end
    end

    def refuse_unsafe(target, keys)
      keys.each do |slot, key|
        if !target.vendor(slot)&.key
          refuse_change :key, I18n.t("memory_setup.refusals.key_unused", provider: target.provider_of(slot))
        elsif key.match?(MemorySetup::CONTROL)
          refuse_change :key, I18n.t("memory_setup.refusals.key_invalid")
        end
      end
    end

    # Full mode reads the LLM slot's own key: the one given now, or the one kept, when the slot keeps its vendor.
    def refuse_full_without_llm_key(target, keys, switched)
      if target.mode == "full"
        kept = switched.exclude?("llm") && Credential.exists?(key: MemorySetup.credential_key("llm"))

        unless target.vendor("llm") && (keys.key?("llm") || kept)
          refuse_change :mode, I18n.t("memory_setup.refusals.full_needs_llm_key")
        end
      end
    end

    # MLX runs on Apple Silicon only, and Brain installs only what its lock pins (Memory::Runtime::Mlx).
    def refuse_local_decider(target)
      if target.provider_of("decider") == "local"
        if !Brain::Platform.current.apple_silicon?
          refuse_change :providers, I18n.t("memory_setup.refusals.decider_local_unsupported")
        elsif !Memory::Runtime::Mlx.pinned?
          refuse_change :providers, I18n.t("memory_setup.refusals.decider_local_unpinned")
        end
      end
    end

    # On an Intel Mac, one that came with a restored Brain keeps nobody from the way out he is told of (P5-12): it runs nowhere there.
    def restored_local_decider?(choices)
      MemorySetup.unsupported("decider", provider_of("decider")).present? && choices.dig("decider", "provider").nil?
    end

    # The owner types the word: in person, in `consent`; through an agent relaying him, as his own quoted words, which
    # the agent cannot fill in for him (as Approval reads a relayed yes). The word is never echoed back: what was typed
    # may be anything, a pasted key included.
    def refuse_untyped_consent(target, switched, consent)
      typed = Current.relaying? ? Current.quote : consent

      if (slot = TYPED_CONSENT.find { needs_consent?(target, switched, it) }) && typed.to_s.squish.downcase != CONSENT_WORD
        refuse_change :consent, I18n.t("memory_setup.refusals.consent_typed", the_slot: I18n.t(slot, scope: "memory_setup.slots_the"),
          what: I18n.t(slot, scope: "memory_setup.sends"), hosts: target.hosts_of(slot).to_sentence, word: CONSENT_WORD)
      end
    end

    def needs_consent?(target, switched, slot)
      target.leaves_machine?(slot) && (consents[slot].blank? || switched.include?(slot))
    end

    def consent_to(target, switched)
      MemorySetup::Catalog.slots.each_with_object(consents.dup) do |slot, consents|
        if !target.leaves_machine?(slot)
          consents.delete(slot)
        elsif needs_consent?(target, switched, slot)
          particulars = { slot:, provider: target.provider_of(slot), hosts: target.hosts_of(slot) }
          track_event :consented, particulars: TYPED_CONSENT.include?(slot) ? particulars.merge(typed: true) : particulars
          consents[slot] = Current.time.iso8601
        end
      end
    end

    # The slots whose key went away with their vendor.
    def replace_keys(switched, keys)
      cleared = (switched - keys.keys).select do |slot|
        Credential.find_by(key: MemorySetup.credential_key(slot))&.destroy!
      end

      keys.each { |slot, value| Credential.find_or_initialize_by(key: MemorySetup.credential_key(slot)).update!(value:) }
      cleared.sort
    end

    # What the events keep of a setup: never a key.
    def summary
      { mode:, providers: MemorySetup::Catalog.slots.index_with { provider_of(it) }, hosts: MemorySetup::Catalog.slots.index_with { hosts_of(it) },
        models: models.compact_blank, slot_models: slot_models.compact_blank, mental_models: }
    end

    def refuse_change(field, message)
      raise Brain::Error::Validation.new(message, field: field.to_s)
    end
end
