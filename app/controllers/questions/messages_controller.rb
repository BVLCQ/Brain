# A reply in a question's thread (D-09): the owner answers back, or the agent asks for more context, while the question is
# open or answered. Replying is not answering, so anyone present replies, Auto-sync too, and the message is signed by its
# side. The thread is the conversation as it happened, so a message is never undone.
class Questions::MessagesController < ApplicationController
  include ReviewWrites

  command "questions.reply", on: :create, kind: :fact, owner_word: "adds a message to the thread, and is no answer", irreversible: true, ui: true,
    params: { body: { type: :string, required: true, max: 10_000, input: :textarea }, **Brain::Commands::Declaration::PROVENANCE },
    example: { body: "É o caio-demo, o da reforma do salão." }

  def create
    question = Question.find_by!(code: Codes.parse(params[:question_id]))
    message = question.reply(params[:body], **provenance)

    respond_with_review t("questions.messages.create.sent", code: question.code), { code: question.code, status: question.status, author: message.author }
  end
end
