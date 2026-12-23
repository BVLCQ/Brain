# Visão geral (the owner's pick C of `cfg-visao`): what asks for attention first, then what is in order, by group. Its
# JSON face is `settings.show` (B-12): every setting an agent may read, a secret only as "definida" or "ausente" (M-05).
class Configurations::OverviewsController < Configurations::BaseController
  command "settings.show", on: :show, kind: :read, ui: true, example: {}

  def show
    respond_to do |format|
      format.html { @overview = Configurations::Overview.new }
      format.json { load_settings }
    end
  end

  private
    def load_settings
      @profile = Profile.order(:id).first
      @areas = Area.order(:name).to_a
      @shifts = Shift.ordered.to_a
      @sources = Source.order(:kind, :key).to_a
      @repositories = Repository.order(:path).to_a
      @doors = DoorSetting.listed
      @harnesses = Harness.order(:slug).to_a
      @preference = Preference.current
      @entries = Nav.entries(owner_keys: @preference.number_keys)
      @memory = MemorySetup.current
      @slots = MemorySetup::Catalog.slots
      @keys_set = Credential.defined_among(@slots.map { MemorySetup.credential_key(it) })
    end
end
