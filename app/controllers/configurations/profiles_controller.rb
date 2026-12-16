# Perfil (C-10, O-01; the owner's pick B of `cfg-perfil`): tabs for Você and Áreas, the one place areas are kept.
class Configurations::ProfilesController < Configurations::BaseController
  TABS = %w[ voce areas ].freeze

  def show
    @tab = params[:aba].presence_in(TABS) || TABS.first
    @profile = Profile.order(:id).first
    @areas = Area.order(:name).to_a
  end
end
