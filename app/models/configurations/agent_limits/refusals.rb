# What an agent brought with the owner's words and a switch that was off refused, in the last days, newest first: Atividade's own record of it
# (Preference::AgentLimits#keep_refused_yes), read. What the agent said is his word for it, never the owner's.
class Configurations::AgentLimits::Refusals
  DAYS = 7
  # The rows on the page at most; an agent that insists may leave a hundred a day.
  LISTED = 30

  # Where he does it himself, by the switch: a page of the menu, or a section of Configurações. The switches of an extension's commands need no
  # line here, for its own page is the place.
  PLACES = {
    **%w[ task_close task_due task_park task_drop task_reopen ].index_with("tarefas"),
    **%w[ task_merge proposal_accept proposal_reject question_answer proposal_batch question_resume rule_grant drive_document drive_give_up ].index_with("revisao"),
    "decision_replace" => "decisoes",
    **%w[ plan_add plan_revise plan_close plan_remove plan_progress deliverable_change ].index_with("planejamento"),
    **%w[ file_copy file_move inbox_read note_edit export_file ].index_with("documentos"),
    "person_merge" => "pessoas", "profile_change" => "profile", "look_change" => "appearance", "source_change" => "sources", "repository_change" => "repositories",
    **%w[ shift_change auto_sync_now auto_sync_schedule ].index_with("routine"),
    **%w[ memory_care memory_pages memory_service memory_rebuild memory_update ].index_with("memory"),
    "health_fix" => "health", **%w[ developer_mode extension_on ].index_with("extensions"),
    **%w[ door_open backup_off ].index_with("doors"), "backup_now" => "backup"
  }.freeze
  # Those he does on the record's own page, whichever area it is of.
  ON_THE_RECORD = %w[ owner_word_undo export_file ].freeze
  # Those with no page of their own: what was done is there, with its Desfazer.
  ON_THE_ACTIVITY = %w[ owner_word_undo run_control ].freeze

  # What a goal or a project gets by these is not there yet: the code of the call is of the one it goes in.
  IN_A_PARENT = %w[ plan.add_project plan.add_deliverable ].freeze

  # `switch` is nil for what has none now: what is his alone, or a command of an extension that is not here.
  Refusal = Data.define(:event, :switch, :permitted, :record, :title, :path) do
    def id = "refusal-#{event.id}"
    def said = event.particulars["said"].to_s
    # Brain's own words for what he does, or a stranger's between quotation marks.
    def act = (switch&.name || event.particulars["name"]).to_s.downcase_first
    def his_alone? = event.particulars["limit"].nil?
    def in_a_parent? = event.particulars["command"].in?(IN_A_PARENT)
    def permittable? = switch.present? && !permitted
  end

  def initialize(limits)
    @limits = limits
  end

  def none? = events.empty?

  # How many still wait: what he permitted since is only to be asked for again.
  def waiting = events.count { !permitted?(it) }

  def listed
    @listed ||= begin
      shown = events.first(LISTED) | [ latest ].compact
      titles = titles_of(shown.filter_map { code_of(it) }.uniq)
      shown.map { |event| refusal(event, titles) }
    end
  end

  def unlisted = events.size - listed.size

  # The one the page shows before he opens the list: the latest that he can permit, or that waits, or that there is.
  def featured?(refusal) = refusal.event == latest

  private
    def events = @events ||= Event.where(action: "preference_agent_yes_refused", created_at: DAYS.days.ago..).order(id: :desc).to_a

    def latest = events.find { switch_of(it) && !permitted?(it) } || events.find { !permitted?(it) } || events.first

    def switch_of(event) = @limits.switch(event.particulars["limit"])
    def permitted?(event) = switch_of(event).then { it.present? && @limits.on?(it) }

    def refusal(event, titles)
      code = code_of(event)
      record = code if titles.key?(code)
      Refusal.new(event:, switch: switch_of(event), permitted: permitted?(event), record:, title: titles[code], path: path_of(event, record))
    end

    # The code came with the agent's call: only one that a record has is shown, and leads anywhere.
    def code_of(event) = Codes.parse(event.particulars["code"])

    def titles_of(codes)
      core = AgentText::Tags.new(codes).to_h.transform_values(&:title)
      core.merge(Brain::Extensions.find_records(codes - core.keys).transform_values { it["title"].to_s })
    end

    # The record's own page where that is the place, or is in it; else the place.
    def path_of(event, record)
      limit, extension = event.particulars["limit"], event.particulars["command"].to_s.split(".").first
      place = place_of(limit, extension)
      page = Nav.record_path(record) || ExtensionPage.record_path(record, on: extension) if record

      if page && (limit.nil? || limit.in?(ON_THE_RECORD) || page.start_with?("#{place}/"))
        page
      else
        (run_page(event) if limit == "run_control") || place
      end
    end

    def run_page(event)
      id = event.particulars["code"].to_s
      routes.run_path(id) if id.match?(/\A\d{1,18}\z/) && Run.exists?(id)
    end

    # Of an extension's command, its own page; with none, or with the extension gone, where they are turned on.
    def place_of(limit, extension)
      if limit.nil? || limit.in?(ON_THE_ACTIVITY)
        routes.activity_path
      elsif limit.start_with?("conversation_")
        routes.conversations_path
      elsif (key = PLACES[limit])
        Nav::SETTINGS.find { it.key == key }&.path || Nav.core_path(key)
      else
        Brain::Extensions.registry.entries(:page).find { it.extension == extension }&.attributes&.fetch(:path) || Nav::SETTINGS.find { it.key == "extensions" }.path
      end
    end

    def routes = Rails.application.routes.url_helpers
end
