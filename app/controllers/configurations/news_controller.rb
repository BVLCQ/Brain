# Novidades (B-15), which the version at the foot of the sidebar opens: one plain sentence per version.
class Configurations::NewsController < Configurations::BaseController
  def show
    @version = Brain::Constants::VERSION
  end
end
