# Novidades (B-15), which the version at the foot of the sidebar opens: one plain sentence per version, with the full
# changelog behind a toggle (Update::News).
class Configurations::NewsController < Configurations::BaseController
  def show
    @version = Brain::Constants::VERSION
    @versions = Update::News.versions
  end
end
