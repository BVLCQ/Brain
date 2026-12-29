# Configurações › Portas as each of its controllers draws it (the page itself, and the folder of the exports it refuses).
module DoorsPage
  private
    def load_doors(chosen)
      @doors = DoorSetting.listed
      @door = @doors.find { it.door == chosen } || @doors.first
      @probe = Connections::Probe.latest(Connections::Probe::CONNECTION)
      @out = @doors.count { it.open? && it.services.any? }
      @hidden = DoorSetting.declared.keys.size - @doors.count(&:extension)
      @exports = Export::Folder.at(Export::Defaults.current.folder)
    end
end
