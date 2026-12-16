# Visão geral (the owner's pick C of `cfg-visao`): what asks for attention first, then what is in order, by group.
class Configurations::OverviewsController < Configurations::BaseController
  def show
    @overview = Configurations::Overview.new
  end
end
