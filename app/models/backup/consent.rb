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
    [ say(:alone, weekday: I18n.t("configurations.backup.show.weekdays")[@settings.weekday - 1], time: @settings.time), say(:folder, folder: @folder), uploads,
      say(:readable), say(:deletes, keep: @settings.keep), say(:off) ]
  end

  def turned_on
    [ say(:turned_on), (uploads if @folder.synced) ].compact.join(" ")
  end

  def turned_off = say(:turned_off)

  private
    def uploads
      @folder.synced ? say(:uploads, service: @folder.synced) : say(:unrecognized)
    end

    def say(key, **) = I18n.t(key, scope: "backups.consent", **)
end
