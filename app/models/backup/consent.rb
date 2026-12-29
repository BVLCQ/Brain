# What turning the weekly copy on means, in the owner's words (review of PR #106): it is the one door that runs alone, so
# nothing here promises an approval of each copy, or a way to take back one already made. The gate's dialog, Portas and the
# toast say it from here.
class Backup::Consent
  def initialize(settings: Backup::Settings.current)
    @settings, @folder = settings, Backup::Folder.current(settings)
  end

  # The act, for the gate's dialog, and when it asks.
  def act = say(:act)
  def when_text = say(:when)

  def lines
    [ line(:alone, weekday: Gate::Line.id(I18n.t("configurations.backup.show.weekdays")[@settings.weekday - 1]), time: Gate::Line.id(@settings.time)), line(:folder, folder: @folder.to_s), uploads,
      line(:readable), line(:deletes, keep: @settings.keep), line(:off) ]
  end

  def turned_on
    [ say(:turned_on), (uploads.plain if @folder.synced) ].compact.join(" ")
  end

  def turned_off = say(:turned_off)

  private
    def uploads
      case @folder.whereabouts
      when :synced then line(:uploads, service: @folder.synced)
      when :own then line(:own)
      else line(:unrecognized)
      end
    end

    def line(key, **) = Gate::Line.say("backups.consent.#{key}", **)
    def say(key, **) = I18n.t(key, scope: "backups.consent", **)
end
