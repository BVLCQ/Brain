# What he gives Objetivos e projetos for his agent to draft the tree from (B-13): his own words, or a file of his, by the way he
# picked. It becomes an original (C-02) on the step's record, whatever becomes of the draft.
class Setup::PlanRequest
  # The three ways to begin, as the page names them: only the first two ask the agent.
  WAYS = %w[ descrever arquivo mao ].freeze
  # The files whose text Brain reads itself, since the agent opens none.
  EXTENSIONS = (Original::Text::PDF_EXTENSIONS + Original::Reading::TEXT_EXTENSIONS).freeze

  # `original` is what the save kept.
  attr_reader :way, :description, :file, :errors, :original

  def initialize(way: nil, description: nil, file: nil)
    @way = way if WAYS.include?(way)
    @description = Setup::PlanDraft::Source.strip(description.to_s.gsub("\r\n", "\n"))
    @file, @errors = file, {}
  end

  # Whether it was kept. What the other way holds is left alone.
  def save
    @errors = { way.to_s => refusal }.compact

    if errors.empty?
      @original = Setup::Given.keep(Setup::PlanDraft.step, files: (way == "arquivo" ? [ file ] : []), text: (description if way == "descrever")).sole
    end
    errors.empty?
  end

  private
    def refusal
      case way
      when "descrever" then description_refusal
      when "arquivo" then file_refusal
      else say(:nothing)
      end
    end

    def description_refusal
      if description.empty?
        say(:nothing)
      elsif description.length > Setup::PlanDraft::SOURCE_MAX
        say(:too_long, max: Setup::PlanDraft.count(Setup::PlanDraft::SOURCE_MAX), count: Setup::PlanDraft.count(description.length))
      end
    end

    def file_refusal
      if file.nil?
        say(:no_file)
      elsif EXTENSIONS.exclude?(File.extname(file.original_filename.to_s.scrub).downcase)
        say(:kind, name: file.original_filename.to_s.scrub)
      else
        Setup::Given.refusal_of(file)
      end
    end

    def say(key, **)
      I18n.t(key, scope: "setup.plan_requests.missing", **)
    end
end
