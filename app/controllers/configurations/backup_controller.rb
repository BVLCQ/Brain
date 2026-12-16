# Backup (spec/06 §6): the backup door's state. Making and restoring a backup come with P6-05.
class Configurations::BackupController < Configurations::BaseController
  def show
    @door = DoorSetting.listed.find { it.door == "backup" }
  end
end
