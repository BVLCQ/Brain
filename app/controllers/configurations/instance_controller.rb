# Instância (the owner's pick D of `cfg-instancia`): this installation, then the danger zone.
class Configurations::InstanceController < Configurations::BaseController
  def show
    @instance = Configurations::Instance.new(address: request.base_url)
  end
end
