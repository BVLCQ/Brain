# A question's page in Revisão (D-09; the owner's pick L of `pergunta`, "Painel do Claude Code"): the question and its
# dialog thread read as the agent's text (untrusted, AgentText), the records its context names, where it sits among
# the open questions of its run, and the item the owner goes to next. The number of queries is the same however long
# the thread is.
class Question::Page
  # One message of the thread: who wrote it (`agent` or `owner`) and its text, read.
  Message = Data.define(:author, :text)
  # A code of the question's context, with its record when Brain holds one (an AgentText::Tag), or nil.
  Context = Data.define(:code, :record)

  # `text` is the question itself, as the agent wrote it; `how` is how the agent says it applied the answer.
  attr_reader :question, :text, :how

  # `review_queue` is the shell's, when the page has one: the queue is scanned once a page.
  def initialize(code, review_queue: nil)
    @review_queue = review_queue
    @question = Question.includes(:messages).find_by!(code: Codes.parse(code.to_s) || code.to_s)
    @text, @how, *@thread = AgentText.read_all([ question.text, question.how, *question.messages.map(&:body) ])
  end

  # The question as one plain line, cleaned like the rest of the agent's text, for the page's title.
  def title
    text.line
  end

  # Why the question was dropped, cleaned as agent text and on one line.
  def drop_reason
    AgentText.new(question.drop_reason, tags: {}).line
  end

  def thread
    question.messages.zip(@thread).map { |message, text| Message.new(author: message.author, text:) }
  end

  # What the agent looked at before asking: the codes the question carries (spec/04's reading of pick L). The other
  # entries of its context (a `permissao` question's `allow:` rule) are not records, so they are not listed.
  def context
    codes = question.context.select { Codes.parse(it) }
    records = AgentText::Tags.new(codes).to_h
    codes.map { Context.new(code: it, record: records[it]) }
  end

  # "1 de 3": this open question among the open questions of the same agent run, in the order it asked them.
  def position
    if question.pending?
      codes = question.run ? Question.pending.where(run: question.run).order(:id).pluck(:code) : [ question.code ]
      [ codes.index(question.code) + 1, codes.size ]
    end
  end

  # The page of the question's source, when it is an original Brain holds.
  def source_path
    if (code = Codes.parse(question.source)) && Original.exists?(code:)
      Nav.record_path(code)
    end
  end

  # Where the owner goes after this one: the next item of the queue.
  def next_item
    (@review_queue || ReviewQueue.new).after(question.code)
  end

  # Whether \"Responder e retomar\" resumes the agent's session for this question (Question#resumable?); when not, the
  # page keeps the step-0 outcome.
  def resumable?
    @resumable ||= question.resumable?
  end

  # The live job of the last resume, whose card the page follows.
  def resume_run
    @resume_run ||= question.resume_runs.first
  end

  # The question's history, from its events.
  def events
    question.events.order(:id).to_a
  end
end
