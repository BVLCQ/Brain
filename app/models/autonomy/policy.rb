# Who may do what (ADR-0003; Brain 2's gates.py, with presence read from the token, D-10 and L-02): the class of the
# command × who speaks × the evidence gives allowed, or the refusal code. It is the one place the rule lives; the
# model enforces it on every event of a declared verb (Eventable#track_event) and on every approval (Approval.grant).
#
# The classes are ADR-0003's: a fact (1), an autonomous change (2), an owner act (3) and a door (4). The voices are
# the owner in person, an agent relaying the owner's words (`relay`), an agent alone, an unattended Auto-sync run, the
# system's own steps and an extension acting for itself (P1-17), which gets no more than an agent alone: it never
# approves and never lowers a gate (R7). The last row says who may approve.
#
# The owner at his phone (`phone`, ADR-0035 item 9) is not there in person: he does what the command running says a phone may do
# (`phone:`, Brain::Commands::Declaration), and never a door nor an approval, whatever it says. Silence is no.
#
# An agent alone may do an owner act only with a decider's yes attached, and only for the verbs that declare it
# (`acts … decided: true`, G-08, P5-08): a duplicate's merge, never an unattended run's, and never an extension's.
class Autonomy::Policy
  KINDS = %w[ fact autonomous owner_act door ].freeze
  VOICES = %w[ owner relay agent unattended system extension phone ].freeze

  # A cell is :allowed, :hard_signal (allowed only on an Evidence of a hard-signal kind, D-01), :verdict (allowed only
  # with a decider's yes, for a verb that declares it), :declared (allowed only inside a command that says so), or the refusal code.
  TABLE = {
    "fact" => { "owner" => :allowed, "relay" => :allowed, "agent" => :allowed, "unattended" => :allowed, "system" => :allowed,
      "extension" => :allowed, "phone" => :declared },
    "autonomous" => { "owner" => :allowed, "relay" => :allowed, "agent" => :hard_signal, "unattended" => :hard_signal, "system" => :allowed,
      "extension" => :hard_signal, "phone" => :declared },
    "owner_act" => { "owner" => :allowed, "relay" => :allowed, "agent" => :verdict, "unattended" => "forbidden_presence", "system" => :allowed,
      "extension" => "gate_required", "phone" => :declared },
    "door" => { "owner" => :allowed, "relay" => :allowed, "agent" => "gate_required", "unattended" => "forbidden_presence",
      "system" => "forbidden_presence", "extension" => "gate_required", "phone" => "forbidden_presence" },
    "approval" => { "owner" => :allowed, "relay" => :allowed, "agent" => "gate_required", "unattended" => "forbidden_presence",
      "system" => "forbidden_presence", "extension" => "gate_required", "phone" => "forbidden_presence" }
  }.freeze

  class << self
    # What the table says for the kind and voice: :allowed, :hard_signal, :verdict, :declared, or the refusal code.
    def cell(kind, voice)
      TABLE.fetch(kind.to_s).fetch(voice.to_s, "forbidden_presence")
    end

    # nil when allowed, else the F-06 code of the refusal. `evidence` is an Evidence kind, or nil for none; `verdict` is
    # true only with a decider's yes attached to a verb that declares it (Eventable); `declared` only inside a command a phone may run.
    def refusal(kind, voice:, evidence: nil, verdict: false, declared: false)
      case cell = cell(kind, voice)
      when :allowed then nil
      when :hard_signal then "gate_required" unless Evidence::KINDS.include?(evidence.to_s)
      when :verdict then "gate_required" unless verdict == true
      when :declared then "forbidden_presence" unless declared == true
      else cell
      end
    end

    # Raises the refusal for whoever speaks now (Current), worded for the action it would have recorded.
    def authorize(kind, action:, evidence: nil, verdict: false)
      voice = Current.voice

      if (code = refusal(kind, voice:, evidence:, verdict:, declared: Current.for_a_phone))
        raise Brain::Error.for(code), refusal_message(kind, voice, action)
      end
      authorize_undo(kind, action) if Current.undoing
    end

    # The owner's switches of what an agent may bring in his name (D-14, Autonomy::Limits), asked of every command a relay calls, once its
    # params are judged. With the one it answers to off, what only his yes allows is refused at once; a fact, or a close that may rest on a
    # hard signal, goes on as the agent's own, without his words, and is refused only where it needed them (Commandable). A switch takes
    # away and never gives: the table above, the gates and the doors judge what it lets by.
    def authorize_relay(declaration)
      Current.limit = Autonomy::Limits.of(declaration)
      return if Current.voice != "relay" || Current.limit.nil? || Current.limit.on?

      if declaration.kind.in?(%w[ fact autonomous ])
        Current.unheard, Current.quote = Current.quote, nil
      else
        refuse_limit Current.limit
      end
    end

    # What a command does that another switch answers for: an undo, an accepted proposal, a job taken up again. His yes to the one command is
    # none to the other, so both are on, or it is refused; and with no switch at all it is his alone. Only a relay's command is asked. `limit`
    # is the switch, or the command that does the same.
    def authorize_carried(limit)
      limit = Autonomy::Limits::BY_COMMAND.fetch(limit) if limit.is_a?(String)
      refuse_limit(limit) if Current.limit && Current.voice == "relay" && !limit&.on?
    end

    # Final for the act: it says who does it, and where. What the agent brought is kept for the owner to see (Commandable).
    def refuse_limit(limit)
      Current.refused_yeses << { limit:, words: Current.unheard || Current.quote }
      message = limit ? I18n.t("autonomy.refusals.limit", name: limit.name, instead: limit.when_off) : I18n.t("autonomy.refusals.limit_none")
      raise Brain::Error::ForbiddenPresence.new(message, limit: limit&.key)
    end

    # What an agent alone is refused, to one whose words of his were not heard: the switch, not what an agent alone is told.
    def refuse_unheard
      refuse_limit(Current.limit) if Current.unheard
    end

    # Raises the refusal no request could lift for whoever speaks now, and nothing else: a cell that waits on evidence
    # or a decider's yes is the model's to judge (Eventable#track_event), once it knows them. A controller calls this
    # before it reads anything.
    def authorize_voice(kind, action:)
      if (code = cell(kind, Current.voice)).is_a?(String)
        raise Brain::Error.for(code), refusal_message(kind, Current.voice, action)
      end
    end

    # The one thing an unattended run does through a door by itself (P-11, ADR-0003 Amendment): an action the door's manifest declares as
    # such, which his consent to the door was to. The table stays as it is, so approving, or running a door in any other way, is
    # refused to it; and nobody else runs a declared action by this.
    def authorize_unattended(setting, action)
      unless Current.voice == "unattended" && setting.unattended?(action)
        raise Brain::Error::ForbiddenPresence, refusal_message("door", Current.voice, "#{setting.door}.#{action}")
      end
    end

    # What an unattended run does through a door under one yes of his that stays (J-05): an action the door's manifest declares so. It only
    # says who may; the yes itself is looked for before each run (Doors::Folder::StandingYes.verify).
    def authorize_standing(setting, action)
      unless Current.voice == "unattended" && setting.standing?(action)
        raise Brain::Error::ForbiddenPresence, refusal_message("door", Current.voice, "#{setting.door}.#{action}")
      end
    end

    # What goes through a door at one press of the owner's, or by his words, with no yes to it apart (J-08): an action the door's manifest declares so. The
    # table's door row says who may, so an agent alone, and a run with nobody present, are refused as they are of every door.
    def authorize_interactive(setting, action)
      authorize("door", action: "#{setting.door}.#{action}")
      raise Brain::Error::GateRequired, I18n.t("approvals.refusals.required", approvable: setting.title) unless setting.interactive_only?(action)
    end

    # What the owner decided, nobody else changes back (his ruling of 2026-12-22, D-11): an agent alone or an extension
    # gets `gate_required` and an unattended run `forbidden_presence`, in the same words, which say what to do instead.
    def refuse_over_owner(message, **details)
      raise Current.presence == "unattended" ? Brain::Error::ForbiddenPresence.new(message, **details) : Brain::Error::GateRequired.new(message, **details)
    end

    private
      # What an undo writes answers to the switch of that act. A fact does only where it takes back what the owner did; and what goes out
      # by a door, which is asked for under a run's own name, to the switch of what it takes back. An act that no switch names answers to those
      # of the commands that do it, which the record knows; with none, it is his alone.
      def authorize_undo(kind, action)
        return if kind.to_s == "fact" && !Current.undoing.by_owner?

        limit = Autonomy::Limits.of_act(action, kind:)
        limit ||= Autonomy::Limits.of_act(Current.undoing.action, kind:) if kind.to_s == "door"
        return authorize_carried(limit) if limit

        commands = Current.undoing.eventable&.commands_to_undo(Current.undoing).presence || [ nil ]
        commands.each { authorize_carried(Autonomy::Limits.of_command(it)) }
      end

      def refusal_message(kind, voice, action)
        return I18n.t("autonomy.refusals.phone") if voice == "phone"

        key = "autonomy.refusals.#{kind}.#{voice}"
        voice.present? && I18n.exists?(key) ? I18n.t(key, action:) : I18n.t("autonomy.refusals.nobody", action:)
      end
  end
end
