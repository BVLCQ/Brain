# The support bundle (spec/08 §9): one zip with no data and no secrets (Health::SupportBundle), downloaded by the
# browser. Saúde and Instância both offer it.
class Configurations::SupportBundlesController < Configurations::BaseController
  def create
    bundle = Health::SupportBundle.new

    send_data bundle.to_zip, filename: bundle.filename, type: "application/zip", disposition: "attachment"
  end
end
