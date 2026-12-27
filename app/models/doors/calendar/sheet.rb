# A calendar's payload as he reads it before his yes (Doors::Calendar): a line for each event that goes in or comes out, with its
# title and its description whole, and then what else is handed over, so nothing of it is out of sight.
class Doors::Calendar::Sheet
  PAST_MIDNIGHT = { "create" => "create_overnight", "unsure" => "unsure_overnight", "stay" => "stay_overnight", "delete" => "delete_overnight" }.freeze

  def initialize(payload)
    @payload = payload
  end

  def lines
    [ *@payload["create"].map { it.key?("id") ? line("stay", it, id: it["id"]) : line(it.key?("unsure") ? "unsure" : "create", it) }, *@payload["delete"].map { line("delete", it, id: it["id"]) },
      say("settings.#{@payload["visibility"]}"), say("looked", from: day(@payload["from"]), to: day(@payload["to"])), say("knows") ]
  end

  def destination
    agent = Harness.find_by(slug: @payload["agent"])&.name
    return I18n.t("doors.calendar.sheet.destination.primary_nobody", zone: @payload["timeZone"]) unless agent

    I18n.t(@payload["calendar"], scope: "doors.calendar.sheet.destination", zone: @payload["timeZone"], agent:)
  end

  private
    def line(act, event, **more)
      from, to = event.values_at("start", "end").map { Time.iso8601(it).in_time_zone(@payload["timeZone"]) }
      overnight = to.to_date != from.to_date

      say(overnight ? PAST_MIDNIGHT[act] : act, day: from.to_date, from: clock(from), to: clock(to), title: event["title"], description: event["description"], **more,
        **(overnight ? { last: to.to_date } : {}))
    end

    def say(key, **) = Gate::Line.say("doors.calendar.sheet.#{key}", **)
    def clock(time) = Gate::Line.id(time.strftime("%H:%M"))
    def day(value) = Time.iso8601(value).in_time_zone(@payload["timeZone"]).to_date
end
