# Configurações › Portas as each of its controllers draws it (the page itself, and the folder of the exports it refuses).
module DoorsPage
  private
    # `chosen` is a door that is listed, or one of an extension that is off, or gone, for what left by it.
    def load_doors(chosen, before: nil)
      @doors = DoorSetting.listed
      @past = DoorSetting.of(Doors::Register.doors - @doors.map(&:door))
      @door = [ *@doors, *@past ].find { it.door == chosen } || @doors.first
      @register = Doors::Register.new(@door.door, before:).tap(&:lines) if @door.extension || @door.in?(@past)
      @probe = Connections::Probe.latest(Connections::Probe::CONNECTION)
      @out = @doors.count { it.open? && it.services.any? }
      @hidden = DoorSetting.declared.keys.size - @doors.count(&:extension)
      @exports = Export::Folder.at(Export::Defaults.current.folder)
    end
end
