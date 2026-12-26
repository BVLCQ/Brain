# The agent's answer to the plan's draft: one JSON document with the lines of a tree, read as data. One that is not whole is
# no draft, since a tree cut short would pass for all he gave.
#
# What is not his is told apart here, never by the agent. A title gets a `mark`: `reworded` when it is not in his words, `denied`
# when he only says it after a "não". A "por quê" or a day that is not in them is left out, for he would be giving a reason or
# a date he never gave.
class Setup::PlanDraft::Answer
  # Past this no answer is a tree he could read.
  LENGTH_MAX = 100_000
  # The levels of a tree, with room for none more than a document that is only nested needs to be refused.
  NESTING_MAX = 10

  def initialize(text, source)
    @text, @source = text.to_s, source
  end

  # The draft's goals, or the words that say why there is none (Run::Warning).
  def goals
    goals = lines(:goals, document["goals"])
    count = count_of(goals)

    if goals.empty?
      refuse :empty
    elsif count > Setup::Tree::LINES_MAX
      refuse :too_many_lines, count:, max: Setup::Tree::LINES_MAX
    else
      goals
    end
  end

  private
    # The document, alone or with words or a fence around it.
    def document
      from, to = @text.index("{"), @text.rindex("}")
      refuse :unreadable if @text.length > LENGTH_MAX || from.nil? || to.nil?

      JSON.parse(@text[from..to], max_nesting: NESTING_MAX).tap { refuse :unreadable unless it.is_a?(Hash) }
    rescue JSON::ParserError
      refuse :unreadable
    end

    def lines(name, given)
      refuse :unreadable unless given.is_a?(Array) && given.all?(Hash)
      given.map { line(name, it) }.reject { it["title"].empty? && under(it).empty? }
    end

    # Only what a line of this level holds: progress, a status or anything else the agent adds is dropped.
    def line(name, given)
      level, title = Setup::Tree::Node::LEVELS.fetch(name), read(given["title"])
      line = { "title" => title, "mark" => mark(title) }
      line["why"] = read(given["why"]).then { @source.says?(it) ? it : "" } if level.fields.include?(:why)
      line[level.date.to_s] = day(given[level.date.to_s]) if level.date
      line[level.under.to_s] = lines(level.under, given[level.under.to_s] || []) if level.under
      line
    end

    def mark(title)
      if title.present?
        @source.says?(title) ? ("denied" if @source.denies?(title)) : "reworded"
      end
    end

    def under(line) = line["projects"] || line["deliverables"] || []
    def count_of(lines) = lines.sum { 1 + count_of(under(it)) }

    def read(value)
      value.is_a?(String) ? AgentText::Cleaning.line(value) : ""
    end

    # As he would type it.
    def day(value)
      date = Date.strptime(value, "%Y-%m-%d") if value.is_a?(String) && value.match?(DueDate::ISO)
      date && @source.names?(date) ? date.strftime("%d/%m/%Y") : ""
    rescue Date::Error
      ""
    end

    def refuse(key, **)
      raise Run::Warning, I18n.t(key, scope: "setup.plan_drafts.unusable", **)
    end
end
