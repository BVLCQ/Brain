# Rotina (B-14): the owner's shifts, several a day if need be, in the machine's time zone.
class Configurations::RoutinesController < Configurations::BaseController
  def show
    @shifts = Shift.ordered.to_a
    @zone = Current.zone
  end
end
