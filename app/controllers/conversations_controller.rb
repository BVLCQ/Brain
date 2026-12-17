# /ask as a conversation (O-02, P-08, spec/04 §4): the panel that ⌘K › Perguntar ao Brain opens over the page (the
# prototype's `perguntar` B, a Turbo frame), `/perguntas` with the kept sessions, and `/perguntas/:id`, one reopened to
# keep asking. A question is a new conversation or the next turn of one; the owner renames and deletes, and an agent may
# only ask and continue (P-15), which the owner acts' class decides (ADR-0003).
class ConversationsController < ApplicationController
  include ActionView::RecordIdentifier

  # The last few sessions a new conversation offers to continue.
  RECENT = 3

  command "memory.conversations_list", on: :index, kind: :read, ui: true, example: {}
  command "memory.ask", on: :create, kind: :fact, irreversible: true, ui: true,
    params: { question: { type: :string, required: true, max: Memory::QUESTION_MAX }, conversation: { type: :integer } },
    example: { question: "o que está atrasado?" }
  command "memory.conversation_rename", on: :update, kind: :owner_act, inverse: "events.undo", ui: true,
    params: { title: { type: :string, required: true, max: Conversation::TITLE_MAX } }, example: { title: "O forno da reforma" }
  command "memory.conversation_delete", on: :destroy, kind: :owner_act, inverse: "events.undo", ui: true, example: {}

  before_action :set_conversation, only: %i[ show edit update destroy ]

  def index
    @conversations = listed

    respond_to do |format|
      format.html
      format.json
    end
  end

  def new
    @recent = listed.first(RECENT)
    @memory_on = Memory.provider.present?
  end

  def show
    @turns = @conversation.turns.to_a
    @memory_on = Memory.provider.present?
  end

  def edit
    @turns = @conversation.turns.to_a
    @memory_on = Memory.provider.present?
  end

  def create
    Conversation.purge_expired
    conversation = Conversation.kept.find(params[:conversation]) if params[:conversation].present?
    @turn = Conversation.ask(params[:question], conversation:)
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

    # The kept sessions, the newest question first, each with how many questions it holds.
    def listed
      Conversation.recent.left_joins(:turns).group(:id).select("conversations.*, COUNT(conversation_turns.id) AS turns_count").to_a
    end
end
