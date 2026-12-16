# Portas (spec/06 §2): each door on or off, with its destinations. Every door is off until the owner turns it on.
class Configurations::DoorsController < Configurations::BaseController
  def show
    @doors = DoorSetting.listed
  end
end
