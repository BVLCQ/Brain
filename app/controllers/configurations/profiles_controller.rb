# Perfil (C-10, O-01; the owner's pick B of `cfg-perfil`): tabs for Você and Áreas, the one place areas are kept. Você
# shows the profile with Editar (e), and the change an agent proposed, which the owner applies (a) or discards (x).
class Configurations::ProfilesController < Configurations::BaseController
  include Formable

  TABS = %w[ voce areas ].freeze

  # The profile's fields, as the command declares them: the one place they are listed, for the dialog and for an agent. They are about
  # him, so the browser is told which of his own it may fill in (WCAG 1.3.5).
  FIELDS = {
    name: { type: :string, max: 200, autocomplete: "name" },
    role: { type: :string, max: 200, autocomplete: "organization-title" },
    email: { type: :string, max: 320, autocomplete: "email" },
    about: { type: :string, max: 10_000, input: :textarea }
  }.freeze

  command "settings.profile_update", on: :update, kind: :owner_act, scope: :profile, ui: true, inverse: "events.undo",
    params: FIELDS, example: { role: "sócio-padeiro e responsável pela expansão" }

  def show
    load_page
  end

  # Editar (e), the dialog over Você with the profile as it is.
  def edit
    show_form edit_form
  end

  def update
    profile = Profile.current
    before = profile.state
    @profile = profile.revise(**submitted(:update).symbolize_keys)
    unchanged = before == @profile.state

    respond_to do |format|
      format.html { redirect_to settings_profile_path, status: :see_other, notice: t(unchanged ? "configurations.profiles.update.unchanged" : "configurations.profiles.update.done") }
      format.json { render :update, layout: "command" }
    end
  end

  private
    def load_page
      @tab = params[:aba].presence_in(TABS) || TABS.first
      @profile = Profile.order(:id).first
      @areas = Area.order(:name).to_a
    end

    def render_page(status)
      set_setting
      load_page
      render :show, status:
    end

    def edit_form(values: {})
      original = Profile.current.state.slice(*Profile::FIELDS)
      form_for(:update, url: settings_profile_path, method: :patch, values: original.merge(values.stringify_keys), originals: original,
        changed_only: true, back: settings_profile_path)
    end

    def refused_form(error)
      edit_form(values: submitted(:update)).refused(error)
    end
end
