# Instância (the owner's pick D of `cfg-instancia`): this installation and the support bundle, then the danger zone,
# whose Desinstalar opens its gate (Configurations::UninstallsController).
class Configurations::InstanceController < Configurations::BaseController
  def show
    @instance = Configurations::Instance.new(address: request.base_url)
    @importable = Brain2::Import.importer_name.present?
    @brain2 = Brain2::Switch::Standing.new unless Demo.for_show?
  end
end
