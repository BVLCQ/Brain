# A conversation with Brain, /ask (O-02, P-08, spec/05 §4): the owner, or an agent over MCP, asks; Brain answers from
# routed recall (Memory::Router), every part labelled with its leg and source, "Não consta" included, or, when asked to
# reflect (P5-07b), from the memory server's LLM, a clue labelled `[memória]`; each follow-up is another turn of the
# same thread. The owner reopens, renames and deletes a conversation; an agent may only open one
# and continue any (P-15): rename and delete are owner acts.
#
# The text lives only here, in the rows: no event carries a question, an answer or a title (events are immutable and go
# into every backup), and no relayed quote either (`keeps_quotes`), since the owner's words would repeat the question.
# A deleted conversation is held for UNDO_WINDOW, when Desfazer can still bring it back; then it is purged: its rows
# are deleted for good and the write-ahead log is truncated, so no copy is kept (P-14; backups made before keep it until
# they rotate out). The primary database runs with SQLite's secure delete always on (config/database.yml), so what the
# purge deletes, and every older image of the row a rename, a follow-up or the discard replaced, is overwritten.
class Conversation < ApplicationRecord
  include Eventable, Refusable

  TITLE_MAX = 80
  UNDO_WINDOW = 10.seconds

  # A follow-up asked at the same moment from the panel and from an agent takes the next position once; the other tries
  # again with the one after.
  RETRIES = 3

  self.keeps_quotes = false

  acts :opened, :asked, as: :fact
  acts :renamed, as: :owner_act, undo: ->(event, **) { rename_back(event) }
  acts :discarded, as: :owner_act, undo: ->(_event, **) { restore }
  acts :restored, as: :owner_act, undo: ->(_event, **) { discard }
  acts :purged, as: :fact, irreversible: "a purged conversation's text is deleted for good (P-14)"

  has_many :turns, -> { order(:position) }, class_name: "ConversationTurn", inverse_of: :conversation, dependent: :delete_all

  scope :kept, -> { where(discarded_at: nil) }
  scope :recent, -> { kept.order(last_asked_at: :desc, id: :desc) }

  validates :title, presence: true, length: { maximum: TITLE_MAX }
  validates :actor_kind, inclusion: { in: Current::ACTOR_KINDS }

  class << self
    # Asks Brain: a new conversation, or the next turn of `conversation`. The banks are asked before anything is written,
    # so no transaction waits on the network.
    def ask(question, conversation: nil, router: Memory::Router.new)
      raise blank_question(question) if blank?(question)

      answer_with(question, router.recall(question.to_s), conversation:)
    end

    # Asks the memory server's LLM instead (P5-07b, spec/05 §6): the panel's Refletir. The reflection is asked once,
    # before anything is written as a recall is, and kept as a turn like any answer, with its label, text and state and
    # nothing else of Memory::Reflection's answer. Outside full mode it is refused before anything is sent.
    def reflect(question, conversation: nil, reflection: Memory::Reflection)
      raise blank_question(question) if blank?(question)

      answer = reflection.new(question.to_s).as_json.slice("label", "text", "state").merge("kind" => ConversationTurn::REFLECTION)
      answer_with(question, answer, conversation:)
    end

    # The conversations whose Desfazer has run out, purged: the purge job's sweep, and each new question's.
    def purge_expired(now: Time.current)
      where.not(discarded_at: nil).where(discarded_at: ..(now - UNDO_WINDOW)).find_each { it.purge_now(now:) }
    end

    # The inverses once the conversation is gone: nothing is left to bring back.
    %i[ restore discard rename rename_back ].each do |verb|
      define_method(verb) { |*| raise Brain::Error::NotFound, I18n.t("conversations.refusals.gone") }
    end

    # Copies the write-ahead log into the database file and truncates it, so the log keeps no old page of a purged row.
    # A reader still on an older snapshot keeps it from finishing (SQLite's busy column), even after the connection's
    # busy timeout: false then. Inside an open transaction the log cannot be checkpointed either: false too, so the job
    # takes over once the transaction is done.
    def truncate_log
      return false if connection.transaction_open?

      busy, = connection.select_rows("PRAGMA wal_checkpoint(TRUNCATE)").first
      busy.to_i.zero?
    end

    private
      def blank?(question)
        question.to_s.gsub(/[[:space:]]/, "").empty?
      end

      def blank_question(question)
        refusal(:asked, :question_blank, field: :question)
      end

      # The answer is ready before the conversation is touched: a new conversation opens with it, or the open one continues.
      def answer_with(question, answer, conversation:)
        conversation ? conversation.continue(question.to_s, answer) : start(question.to_s, answer)
      end

      def start(question, answer)
        transaction do
          conversation = create!(title: title_for(question), last_asked_at: Time.current, **voice)
          conversation.send(:add_turn, question, answer)
        end
      end

      def title_for(question)
        question.squish.truncate(TITLE_MAX, omission: "…")
      end

      def voice
        { presence: Current.presence, actor_kind: Current.actor_kind, actor_name: Current.actor_name }
      end
  end

  def continue(question, answer)
    attempts = 0
    begin
      transaction { add_turn(question, answer) }
    rescue ActiveRecord::RecordNotUnique
      (attempts += 1) < RETRIES ? retry : raise
    end
  end

  def rename(title)
    require_owner_gate(:renamed, :owner_only)

    transaction do
      refuse_gone
      update!(previous_title: self.title, title: title.to_s.strip)
      track_event :renamed
    end
  end

  # A rename's undo: the title before it, which the row keeps (`previous_title`), never the event. The row keeps one, so
  # only the last rename comes back: an earlier one, with another rename after it, undone or not, is refused.
  def rename_back(event)
    if events.where(action: "conversation_renamed").where("id > ?", event.id).exists?
      raise Brain::Error::Validation, I18n.t("conversations.refusals.rename_not_last")
    end

    rename(previous_title)
  end

  # Deleted, for UNDO_WINDOW: Desfazer brings it back, and after it the purge deletes it for good.
  def discard
    require_owner_gate(:discarded, :owner_only)

    transaction do
      refuse_gone
      update!(discarded_at: Time.current)
      track_event :discarded
    end
    purge_later
  end

  # Desfazer, while the window is open: after it the conversation is the purge's, even if the purge has not run yet.
  def restore
    require_owner_gate(:restored, :owner_only)

    transaction do
      raise gone unless reloaded? && restorable?
      update!(discarded_at: nil)
      track_event :restored
    end
  end

  def discarded?
    discarded_at.present?
  end

  def restorable?(now: Time.current)
    discarded? && discarded_at > now - UNDO_WINDOW
  end

  def purge_later
    Conversation::PurgeJob.set(wait: UNDO_WINDOW + 1.second).perform_later(self)
  end

  # Deletes the conversation and its turns for good, once its Desfazer ran out, then truncates the write-ahead log; a
  # reader that holds the log leaves the truncation to a job that tries again. The event says only how many turns went.
  # It is the system's own step, whoever's request swept it (an agent's question sweeps too).
  def purge_now(now: Time.current)
    purged = Current.set(presence: "system", actor_kind: "system", actor_name: nil, quote: nil) do
      transaction do
        if reloaded? && discarded? && !restorable?(now:)
          track_event :purged, particulars: { turns: turns.count }
          turns.delete_all
          delete
        end
      end
    end

    Conversation::TruncateLogJob.perform_later if purged && !self.class.truncate_log
  end

  # The name of the agent or the unattended run that opened it (P-15), nil when the owner did.
  def agent_mark
    actor_name.presence || I18n.t("conversations.agent") if presence.in?(%w[ agent unattended ])
  end

  private
    def add_turn(question, answer)
      refuse_gone

      position = (turns.maximum(:position) || 0) + 1
      turn = turns.create!(position:, question:, answer:, presence: Current.presence, actor_kind: Current.actor_kind,
        actor_name: Current.actor_name)
      update!(last_asked_at: Time.current)
      prov = "sistema" if Current.agent_voice?
      if position == 1
        track_event :opened, particulars: { position: }, prov:
      else
        track_event :asked, particulars: { position: }, prov:
      end
      turn
    end

    def refuse_gone
      raise gone unless reloaded? && !discarded?
    end

    # The row read again inside the write's transaction, so a delete or a purge that landed meanwhile (while recall
    # waited on the banks, say) refuses the write. Rails opens SQLite's transactions IMMEDIATE, so the write lock is held
    # from the read on. False when the row is gone.
    def reloaded?
      reload
      true
    rescue ActiveRecord::RecordNotFound
      false
    end

    def gone
      Brain::Error::NotFound.new(I18n.t("conversations.refusals.gone"))
    end
end
