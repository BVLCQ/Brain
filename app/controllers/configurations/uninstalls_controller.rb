# Desinstalar (spec/08 §9): its gate on Instância's page, and the uninstall it starts (Uninstall). The owner's alone,
# in person: this controller has no JSON face.
class Configurations::UninstallsController < Configurations::BaseController
  before_action :set_instance
  before_action :show_last_page, if: -> { Uninstall.under_way }

  def show
    @uninstall = Uninstall.new(items: Uninstall::ITEMS)
    render "configurations/instance/show"
  end

  def create
    @uninstall = Uninstall.new(uninstall_params)

    if @uninstall.save
      render :create, status: :created # Turbo draws nothing of a form's plain 200, and this page is the last he reads of Brain.
    else
      render "configurations/instance/show", status: :unprocessable_entity
    end
  rescue Brain::Error => error
    flash.now[:alert] = error.message
    render "configurations/instance/show", status: error.status
  end

  private
    # A reload, or a press on a page of before, shows what is happening: it asks for nothing again.
    def show_last_page
      @uninstall = Uninstall.under_way
      render :create, status: (request.get? || request.head?) ? :ok : :created
    end

    def set_instance
      @instance = Configurations::Instance.new(address: request.base_url)
      @importable = Brain2::Import.importer_name.present?
      @brain2 = Brain2::Switch::Standing.new unless Demo.for_show?
    end

    def uninstall_params
      params.expect(uninstall: [ :delete_data, :delete_brain2, :confirmation, items: [] ])
    end
end
