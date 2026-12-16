# Atualização (B-08): the version this machine runs. Checking for and applying a new one come with P8-05.
class Configurations::UpdateController < Configurations::BaseController
  def show
    @version = Brain::Constants::VERSION
  end
end
