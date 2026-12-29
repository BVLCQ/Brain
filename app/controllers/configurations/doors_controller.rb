# Portas (spec/06 §2; the owner's pick D of `cfg-portas`, "Lista e detalhe"): the doors on the left, the one chosen
# (`?porta=`) on the right with what it does, its switch and what left by it (`?antes=`, the runs before that one). Every door is off until the
# owner turns it on.
class Configurations::DoorsController < Configurations::BaseController
  include DoorsPage

  def show
    load_doors(params[:porta], before: params[:antes])
  end
end
