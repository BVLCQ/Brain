# /ask as a conversation (O-02, P-08, spec/04 §4): the panel that ⌘K › Perguntar ao Brain opens over the page (the
# prototype's `perguntar` B, a Turbo frame), `/perguntas` with the kept sessions, and `/perguntas/:id`, one reopened to
# keep asking. A question is a new conversation or the next turn of one, answered by routed recall or, with Refletir
# (P5-07b, spec/05 §6), by the memory server's reflection; the owner renames and deletes, and an agent may only ask
# and continue (P-15), which the owner acts' class decides (ADR-0003).
class ConversationsController < ApplicationController
  include ActionView::RecordIdentifier

  # The last few sessions a new conversation offers to continue.
  RECENT = 3

  command "memory.conversations_list", on: :index, kind: :read, ui: true, example: {}
  command "memory.ask", on: :create, kind: :fact, owner_word: "asks, in a conversation of its own", irreversible: true, ui: true,
    params: { question: { type: :string, required: true, max: Memory::QUESTION_MAX }, conversation: { type: :integer },
      reflect: { type: :boolean } },
    example: { question: "o que está atrasado?" }
  command "memory.conversation_rename", on: :update, kind: :owner_act, inverse: "events.undo", ui: true,
    params: { title: { type: :string, required: true, max: Conversation::TITLE_MAX } }, example: { title: "O forno da reforma" }
  command "memory.conversation_delete", on: :destroy, kind: :owner_act, inverse: "events.undo", ui: true, example: {}

  before_action :set_conversation, only: %i[ show edit update destroy ]

  rescue_from Brain::Error, ActiveRecord::RecordInvalid, ActiveRecord::RecordNotFound, with: :refuse_in_panel

  def index
    @conversations = listed

    respond_to do |format|
      format.html
      format.json
    end
  end

  def new
    @recent = listed(limit: RECENT)
    load_panel_state
  end

  def show
    load_conversation
  end

  def edit
    load_conversation
  end

  # Perguntar asks a recall; Refletir (`reflect`) asks the memory's reflection on the same box (P5-07b), refused as
  # `memory.reflect` is where it does not run.
  def create
    Conversation.purge_expired
    conversation = Conversation.kept.find(params[:conversation]) if params[:conversation].present?
    @turn = if @checked_params["reflect"] == true
      Conversation.reflect(params[:question], conversation:)
    else
      Conversation.ask(params[:question], conversation:)
    end
    @conversation = @turn.conversation

    respond_to do |format|
      format.html { redirect_to conversation_path(@conversation, anchor: dom_id(@turn)), status: :see_other }
      format.json
    end
  end

  def update
    @conversation.rename(params[:title])

    respond_to do |format|
      format.html { redirect_to conversation_path(@conversation), status: :see_other, notice: t("conversations.update.done") }
      format.json
    end
  end

  def destroy
    @conversation.discard

    respond_to do |format|
      format.html { redirect_to conversations_path, status: :see_other, notice: t("conversations.destroy.done") }
      format.json
    end
  end

  private
    def set_conversation
      @conversation = Conversation.kept.find(params[:id])
    end

    # The open conversation with its turns, and the reflections' texts read together so the panel asks no query of its
    # own: one reading per turn, in the turns' order (nil for a recall's, or a reflection that answered nothing).
    def load_conversation
      @turns = @conversation.turns.to_a
      texts = @turns.map { it.reflection_text if it.reflection? && it.reflection_state == "answered" }
      reflections = AgentText.read_all(texts.compact)
      @readings = texts.map { it ? reflections.shift : nil }
      load_panel_state
    end

    # What the composer and its footer say: whether memory is on, and whether Refletir runs here (full mode on a provider
    # that reflects), neither asking the server.
    def load_panel_state
      @memory_on = Memory.provider.present?
      @reflect_on = Memory.reflecting?
    end

    # The kept sessions, the newest question first, each with how many questions it holds; all of them, or the first few.
    def listed(limit: nil)
      Conversation.recent.left_joins(:turns).group(:id).select("conversations.*, COUNT(conversation_turns.id) AS turns_count").limit(limit).to_a
    end

    # A write the model refused, on the owner's page: back to the panel with the reason in a toast, in his words (L-07),
    # inside the panel's frame as on its own address. An error page has no `ask_panel` frame, so Turbo would write
    # "Content missing" into the panel. A read keeps Commandable's answer (a deleted conversation's address is a 404),
    # and the JSON face F-06's.
    def refuse_in_panel(error)
      if request.format.json? || query_only?
        case error
        when ActiveRecord::RecordNotFound then render_not_found(error)
        when ActiveRecord::RecordInvalid then render_record_invalid(error)
        else render_error(error)
        end
      else
        redirect_to panel_after_refusal, status: :see_other, alert: refusal_words(error)
      end
    end

    # The conversation the write was on, while it is kept (the rename form again for a rename); otherwise a new one for a
    # question, and the sessions for the rest.
    def panel_after_refusal
      id = params[:id] || params[:conversation]

      if id.present? && Conversation.kept.exists?(id:)
        action_name == "update" ? edit_conversation_path(id) : conversation_path(id)
      else
        action_name == "create" ? new_conversation_path : conversations_path
      end
    end

    def refusal_words(error)
      case error
      when ActiveRecord::RecordNotFound then t("conversations.refusals.gone")
      when ActiveRecord::RecordInvalid then error.record.errors.full_messages.to_sentence
      else Form::Definition.owner_words(error.message)
      end
    end
end
