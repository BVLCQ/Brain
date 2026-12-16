# Saúde (B-07): the checks the model runs, one row each, with its level and its cause in plain words. Their fixes come
# with P8-07.
class Configurations::HealthController < Configurations::BaseController
  def show
    @findings = Health::Checks.all
  end
end
