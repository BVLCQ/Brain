# The tags of the codes an agent's text names (U13, M-06): each code that names a record Brain holds, with the
# record's own title, its status in plain words and its page, looked up together, a fixed number of queries per kind
# of record. A code no record holds has no tag. A late or blocked record carries its tone (`:late`, `:blocked`), which
# the page shows beside the tag.
class AgentText::Tags
  def initialize(codes)
    @codes = codes.group_by { kind_of(it) }.except(nil)
  end

  def to_h
    @codes.flat_map { |kind, codes| send(kind, codes) }.index_by(&:code)
  end

  private
    def kind_of(code)
      sequence, = Codes.split(code)

      case sequence
      when Codes::DELIVERABLE_SEQUENCE then :deliverables
      else { "TASK" => :tasks, "PROJ" => :projects, "GOAL" => :goals, "PROP" => :proposals, "ASK" => :questions,
        "DEC" => :decisions, "WIN" => :wins, "SRC" => :originals }[sequence]
      end
    end

    def tasks(codes)
      tasks = Task.where(code: codes).to_a
      blocked = Task.blocked.where(id: tasks.map(&:id)).pluck(:id).to_set

      tasks.map do |task|
        if blocked.include?(task.id)
          tag(task, task.title, status("bloqueada"), :blocked)
        elsif task.late?
          tag(task, task.title, late(task.days_late), :late)
        else
          tag(task, task.title, status(task.status))
        end
      end
    end

    def deliverables(codes)
      Deliverable.where(code: codes).map do |deliverable|
        if deliverable.late?
          tag(deliverable, deliverable.title, late(deliverable.days_late), :late)
        else
          tag(deliverable, deliverable.title, status(deliverable.state))
        end
      end
    end

    def projects(codes)
      Project.where(code: codes).map { tag(it, it.title, status(it.status)) }
    end

    def goals(codes)
      Goal.where(code: codes).map { tag(it, it.title, status(it.status)) }
    end

    def proposals(codes)
      Proposal.where(code: codes).map { tag(it, it.summary, status(it.status)) }
    end

    def questions(codes)
      Question.where(code: codes).map { tag(it, it.text, status(it.status)) }
    end

    def decisions(codes)
      Decision.where(code: codes).map { tag(it, it.title, status(it.status)) }
    end

    def wins(codes)
      Win.where(code: codes).map { tag(it, it.title, nil) }
    end

    def originals(codes)
      Original.where(code: codes).includes(:artifact, file_attachment: :blob).map do |original|
        tag(original, original.artifact&.title || original.file.filename.to_s, nil)
      end
    end

    def tag(record, title, status, tone = nil)
      AgentText::Tag.new(code: record.code, title:, status:, tone:, path: Nav.record_path(record.code))
    end

    def status(value)
      I18n.t(value, scope: "agent_text.statuses")
    end

    def late(days)
      I18n.t("agent_text.late", days:)
    end
end
