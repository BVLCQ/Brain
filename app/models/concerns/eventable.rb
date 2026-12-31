# Records a domain change as an Event, in the caller's transaction (the Fizzy pattern, ADR-0001). Presence, actor
# and quote come from Current, which authentication sets; a caller cannot pass them.
#
# A model declares the verbs Brain 2 treated specially:
# - `facts`: an agent must name the source (core.FACT_TYPES);
# - `owner_acts`: refused while nobody is present (core.NIGHT_FORBIDDEN, D-10), before anything the event lacks is looked at.
#   A verb declared an owner act or a door (`acts`, below) is one already.
#
# And, with `acts`, each verb's class and undo (ADR-0003, the undo registry):
#
#   acts :closed, as: :autonomous, undo: ->(event, **provenance) { reopen(reason: event.undo_reason, **provenance) }
#   acts :revoked, as: :owner_act, irreversible: "a revoked token stays revoked"
#
# The class is one of Autonomy::Policy::KINDS, and the policy reads it on every event of the verb. An autonomous
# change, an owner act or a door names its inverse, or why it has none; a fact may name its inverse. Event#undo runs
# the inverse on the record (on its class, when the record is gone) with the event and the undoer's provenance.
#
# An owner act may also declare `decided: true`: an agent alone may then do it with a decider's yes attached (G-08,
# P5-08), as a duplicate's merge does, and the event keeps the verdict. A verb that does not declare it takes none.
#
# Two more, for what the owner decided and nobody else changes back (D-11). `opposite:` is the verb that takes this one
# back, and `about:` the particular that says of what: an agent alone never does the one after he did the other
# (Autonomy::OwnerWord). `opposite:` may name several verbs, `about:` may work the matter out of the particulars, and
# `keeps:` lists the values that end a matter once he gave them. `withdraws: true` says the inverse only withdraws a
# consent, the safe side, so anyone may undo the verb, his own included; what would take a protection away refuses that
# itself (DoorSetting#turn_off). `brings_back: true` is a removal's: its inverse puts the record back on its own row, so the
# record's earlier events still reach it, and it is the only inverse that runs with the record gone (Event::RemovalTest
# walks them all). `apart: true` is a verb whose events each stand alone, one for each thing the record had outside Brain (a plan's
# blocks in the calendar): no event but its own undo stands in the way of undoing one, nor does one in the way of another's. `beside: true` is a verb on another side of the record than the rest (where an export stands on Drive,
# beside its files): neither side's later change stands in the way of undoing the other's (Event::Undoable.later_changes). `alone: true` is what a round of
# Auto-sync did outside Brain by what the owner let it do: it rests on no evidence, and "O que o agente fez sozinho" lists it
# all the same (Event.done_alone). `elsewhere:` is for a verb whose undo is an act of its own on another page: its event has no inverse
# (`irreversible:` says why), and what its line offers instead is worked out here, for all of them at once (Event.undone_elsewhere).
module Eventable
  extend ActiveSupport::Concern

  # What the presence says when the caller does not (core.py `_normalize`): the owner declares, in the panel or in
  # the chat an agent relays, or on his phone; the system's own steps are `sistema`. An agent always states its provenance.
  DEFAULT_PROVENANCE = { "owner" => [ "declarado", "painel" ], "relay" => [ "declarado", "chat" ], "phone" => [ "declarado", "celular" ],
    "system" => [ "sistema", nil ] }.freeze

  # A verb's class, and its undo: the inverse, or why there is none; and what of the owner's it could take back.
  Act = Data.define(:kind, :undo, :irreversible, :decided, :opposite, :about, :keeps, :withdraws, :brings_back, :beside, :apart, :alone, :elsewhere) do
    def initialize(kind:, undo: nil, irreversible: nil, decided: false, opposite: nil, about: nil, keeps: [], withdraws: false, brings_back: false, beside: false, apart: false, alone: false, elsewhere: nil) = super
  end

  included do
    # Spelled from the top: an extension's record type lives in Brain::Extensions, beside the events it hands out.
    has_many :events, as: :eventable, class_name: "::Event"

    class_attribute :fact_verbs, :owner_act_verbs, instance_accessor: false, default: [].freeze
    class_attribute :declared_acts, instance_accessor: false, default: {}.freeze
    class_attribute :title_ending, instance_accessor: false
    class_attribute :brain2_reading, instance_accessor: false

    # Whether its events keep the owner's words an agent relayed (`quote`). A record whose text must not outlive it
    # (an /ask conversation, P-14) keeps none: the relay still decides the voice, and its events say only `via`.
    class_attribute :keeps_quotes, instance_accessor: false, default: true
  end

  class_methods do
    def facts(*verbs)
      self.fact_verbs = (fact_verbs + verbs.map(&:to_s)).freeze
    end

    def owner_acts(*verbs)
      self.owner_act_verbs = (owner_act_verbs + verbs.map(&:to_s)).freeze
    end

    def acts(*verbs, as:, undo: nil, irreversible: nil, decided: false, opposite: nil, about: nil, keeps: [], withdraws: false,
      brings_back: false, beside: false, apart: false, alone: false, elsewhere: nil)
      kind = as.to_s
      unless Autonomy::Policy::KINDS.include?(kind) && (undo.nil? || undo.lambda?) && (undo.nil? || irreversible.blank?) &&
          (kind == "fact" || undo || irreversible.present?)
        raise ArgumentError, "#{name}: #{verbs.join(", ")} (#{kind}) declares its inverse or why it is irreversible (ADR-0003)"
      end
      raise ArgumentError, "#{name}: only an undoable owner act is decided by the decider (G-08)" if decided && !(kind == "owner_act" && undo)
      raise ArgumentError, "#{name}: only a verb with an inverse withdraws a consent by it" if withdraws && undo.nil?
      raise ArgumentError, "#{name}: only a verb with an inverse brings a record back by it" if brings_back && undo.nil?
      raise ArgumentError, "#{name}: a verb undone elsewhere says why its event is not (`irreversible:`)" if elsewhere && irreversible.blank?

      owner_acts(*verbs) if kind.in?(%w[ owner_act door ])
      act = Act.new(kind:, undo:, irreversible: irreversible.presence, decided:, opposite: Array(opposite).map(&:to_s).presence,
        about: about.is_a?(Symbol) ? about.to_s : about, keeps:, withdraws:, brings_back:, beside:, apart:, alone:, elsewhere:)
      self.declared_acts = declared_acts.merge(verbs.to_h { [ it.to_s, act ] }).freeze
    end

    # How his Brain 2 events speak on records of this type: each of its actions is the verb that says the same, or a text that
    # says why it holds no word of his. `fields` are Brain 2's names of what an edit changes, and Brain's. A type with no
    # events there says so (`none:`); one that says nothing fails test/static/brain2_words_test.rb.
    def brain2_words(actions = {}, fields: {}, none: nil)
      self.brain2_reading = { actions: actions.transform_keys(&:to_s), fields: fields.transform_keys(&:to_s), none: }.freeze
    end

    # What says a record of this type was ended for good (a status, or a scope), the actions that end one, and those that
    # bring one back: a title the owner ended is his (Autonomy::TitleWord).
    def ends_titles(status = nil, ends:, backs:, title: :title, &ended)
      self.title_ending = Autonomy::TitleWord::Ending.new(ended: ended || -> { where(status:) }, ends:, backs:, title:)
    end

    # His word on a title, when it stands against an agent giving it to a record; `source` is where a new one comes from, and
    # `among` the records that share its list of titles.
    def title_word(title, source: nil, among: all)
      Autonomy::TitleWord.new(self, title, among:).then { it if it.event } if title_ending
    end

    # The declaration of an event's action (`task_closed`), or nil when the verb was not declared.
    def act_of(action)
      declared_acts[action.to_s.delete_prefix("#{event_prefix}_")]
    end

    # The actions of its verbs that are beside the rest (`beside:`).
    def beside_actions = declared_acts.select { |_, act| act.beside }.keys.map { "#{event_prefix}_#{it}" }

    # The actions of its verbs whose events each stand alone (`apart:`).
    def apart_actions = declared_acts.select { |_, act| act.apart }.keys.map { "#{event_prefix}_#{it}" }

    def event_prefix
      name.demodulize.underscore
    end
  end

  # `evidence` is the hard signal an autonomous change rests on (an Evidence, D-01); the event keeps its id. `verdict`
  # is the decider's (a MemoryProvider::Verdict) for a verb declared `decided`; the event keeps it.
  def track_event(verb, particulars: {}, prov: nil, source: nil, occurred_on: nil, evidence: nil, verdict: nil)
    action = "#{self.class.event_prefix}_#{verb}"
    default_prov, default_source = DEFAULT_PROVENANCE[Current.voice]
    prov ||= default_prov
    source ||= default_source

    Brain::Extensions.authorize_write(self.class)
    refuse_without_owner(verb, action)
    refuse_unsourced(verb, action, prov, source)
    authorize(verb, action, evidence, verdict)
    refuse_against_owner_word(verb, action, particulars, source)

    # A relayed act records how the owner's words came in (ADR-0003's `approved_via`, D-06): the CLI or MCP.
    particulars = particulars.merge(via: Current.via) if Current.voice == "relay" && Current.via
    particulars = particulars.merge(evidence_id: evidence.id) if evidence
    # Whose act an extension's event is (Event#by_owner?): the caller of its command, or the extension itself.
    particulars = particulars.merge(voice: Current.voice) if Current.acting_extension
    # The verdict's word rides the event; its tokens do not (P5-09b): they are the usage record's, and events
    # are immutable and go into every backup.
    particulars = particulars.merge(verdict: verdict.to_h.except(:input_tokens, :output_tokens)) if verdict
    events.create! action:, code: (code if respond_to?(:code)), particulars:, prov:, source:,
      occurred_on: occurred_on || Current.today, undoes_event: Current.undoing,
      presence: Current.presence, actor_kind: Current.actor_kind, actor_name: Current.actor_name, quote: (Current.quote if self.class.keeps_quotes),
      device: Current.device
  end

  # The commands that do what undoing that event does, where no switch of Limites dos agentes names the act (Autonomy::Policy): a record whose
  # commands are its package's knows them (ExtensionRecord). A nil among them is an act no command does.
  def commands_to_undo(_event) = []

  # What the owner did to this record, the oldest first: in person or through an agent with his words (Event#by_owner?),
  # of these actions, or of any. The one place a rule asks what his word on a record was (his ruling of 2026-12-22, #69).
  def owner_events(*actions, since: 0)
    scope = events.where(id: since.succ..)
    scope = scope.where(action: actions) if actions.any?
    scope.order(:id).select(&:by_owner?)
  end

  # What each event of his decided here, the newest first. A record whose events write under several verbs says what each one
  # holds (`words_of`: Person::Mergeable; Task::Decisions reads a task's whole timeline).
  def owner_words
    owner_events.reverse.flat_map do |event|
      words_of(event).map { |verb, particulars| Autonomy::OwnerWord::Word.new(event:, verb: verb.to_s, particulars:) }
    end + carried_owner_words
  end

  # What an event recorded on ANOTHER record decided here, the oldest last (D-11, #70): Brain 2 keeps `decision.made` on the
  # decision that replaced one (Decision::Supersedable) and a merge on the one who went (Person::Mergeable), and his word must
  # be read on the record it changes, as a task reads its `unblocks` (Task::Decisions).
  def carried_owner_words = []

  # The owner's word that this change would take back, were an agent to make it (Autonomy::OwnerWord::Matter), or nil.
  def owner_word_against(verb, particulars)
    act = self.class.declared_acts[verb.to_s]
    Autonomy::OwnerWord.new(self, verb, act, particulars.as_json).against if act&.opposite
  end

  # Every field an edit of it may change, as it stands, under the names its events keep.
  def fields_now = state.as_json

  # The same, as they stood before the save this transaction just made, if it made one.
  def fields_before = fields_now.then { |now| now.merge(saved_changes.transform_values(&:first).slice(*now.keys)) }

  # Why the record would not take that value in that field, in words, before he is asked for it (Proposal::Change); or nil.
  def change_problem(_field, _value) = nil

  # A field of it, as a proposal to change what he decided there names it (Proposal::Change); nil where his yes makes no
  # change to it by itself.
  def change_words(field)
    Gate::Line.say("proposals.change.fields.#{field}") if I18n.exists?("proposals.change.fields.#{field}")
  end

  # What a field holds, as that proposal says it to him: the value, unless the record has a word for it.
  def change_value(_field, value) = value

  # The event by which the owner ended this record, while it is the last word on it; or nil.
  def ended_by_owner(ending = self.class.title_ending)
    if ending&.ended?(self)
      events.where(action: ending.ends | ending.backs).order(:id).last&.then { it if it.by_owner? }
    end
  end

  # Whether being ended speaks for its title. A task that went into another one is that one's (Task::OpenableAgain).
  def ends_title?(_ending) = true

  # Whether its title is in use, at that event or since: it is still there, and was not done with before.
  def title_lives?(_since) = true

  # The records its title must differ from: every one of its type.
  def title_siblings = self.class.all

  private
    # An event's words, as the record's own commands would have recorded them: [ verb, particulars ].
    def words_of(event)
      return (@brain2_words ||= Autonomy::Brain2Words.new(self)).of(event) if event.action.start_with?("v2_")

      [ [ event.action.delete_prefix("#{self.class.event_prefix}_"), event.particulars ] ]
    end

    def refuse_without_owner(verb, action)
      if Current.presence == "unattended" && (Current.actor_kind == "owner" || self.class.owner_act_verbs.include?(verb.to_s))
        raise Brain::Error::ForbiddenPresence, I18n.t("events.refusals.unattended", action:)
      end
    end

    def refuse_unsourced(verb, action, prov, source)
      if prov && Event::PROVENANCES.exclude?(prov)
        refuse :prov, I18n.t("events.refusals.prov_invalid", action:, value: prov)
      elsif agent_speaking? && prov.blank?
        refuse :prov, I18n.t("events.refusals.prov_required", action:)
      elsif agent_speaking? && source.blank? && self.class.fact_verbs.include?(verb.to_s)
        refuse :source, I18n.t("events.refusals.source_required", action:)
      end
    end

    # ADR-0003: the verb's class × who speaks × the evidence. A verb no model declared answers to the checks above only, but from a phone,
    # which is refused all that no command opens to it.
    def authorize(verb, action, evidence, verdict)
      raise ArgumentError, "#{action}: the evidence is an Evidence, not a #{evidence.class}" unless evidence.nil? || evidence.is_a?(Evidence)
      act = self.class.declared_acts[verb.to_s]
      refuse_undecided(action, act, verdict) if verdict

      if act
        Autonomy::Policy.authorize(act.kind, action:, evidence: evidence&.kind, verdict: verdict&.yes? == true)
      elsif Current.voice == "phone"
        Autonomy::Policy.authorize("fact", action:)
      end
    end

    def refuse_against_owner_word(verb, action, particulars, source)
      return unless Current.agent_voice?

      if (word = title_word_against(verb, particulars, source:))
        Autonomy::Policy.refuse_over_owner(I18n.t("events.title_ended.refused", action:, code: word.record.code, sentence: word.sentence), review_code: word.record.code)
      elsif (his = (ended_by_owner if given_title(verb, particulars)))
        refuse_owner_word(action, his)
      elsif (matter = owner_word_against(verb, particulars))
        change = Proposal::Change.to_ask(matter)
        refuse_owner_word(action, matter.event, change:, moving: (Proposal::Change.moved_fields(matter) if change.nil?))
      end
    end

    # With what to propose to him, when his yes can make this very change (Proposal::Change); or, when the change would
    # move more than its field, why nothing is offered for his yes to make.
    def refuse_owner_word(action, his, change: nil, moving: nil)
      code = try(:code)
      key = moving.present? ? :owner_word_moves : (change ? :owner_word_change : :owner_word)
      message = I18n.t(key, scope: "events.refusals", action:, code: code || try(:name), event: his.id, fields: moving.to_a.join(" e "),
        ask: change.to_h.to_json)
      Autonomy::Policy.refuse_over_owner(message, review_code: code, propose: change)
    end

    def title_word_against(verb, particulars, source: nil)
      title = given_title(verb, particulars)
      # Not itself: it is saved by now, and holds the title it is given.
      self.class.title_word(title, source: (source unless particulars.key?(:before)), among: title_siblings.where.not(id:)) if title
    end

    def given_title(verb, particulars)
      Autonomy::TitleWord.given(verb, particulars, self.class.title_ending.title) if self.class.title_ending
    end

    def refuse_undecided(action, act, verdict)
      raise ArgumentError, "#{action}: the verdict is a Verdict, not a #{verdict.class}" unless verdict.is_a?(Brain::Extensions::MemoryProvider::Verdict)
      raise ArgumentError, "#{action}: only a verb that declares it takes a decider's verdict" unless act&.decided
    end

    def refuse(field, message)
      raise Brain::Error::Validation.new(message, field: field.to_s)
    end

    # An agent, an unattended run or an extension: each states its provenance (an extension has no default, P1-17).
    def agent_speaking?
      Current.presence.in?(%w[ agent unattended ]) || Current.acting_extension.present?
    end
end
