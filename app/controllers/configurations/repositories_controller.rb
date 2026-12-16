# Repositórios (G-04): the local repositories Brain fetches, never pulls, merges or pushes.
class Configurations::RepositoriesController < Configurations::BaseController
  def show
    @repositories = Repository.order(:path).to_a
  end
end
