# Aparência (the owner's pick C of `cfg-aparencia`): tabs for the theme, the number keys (O-09) and the app.
class Configurations::AppearanceController < Configurations::BaseController
  TABS = %w[ tema teclas app ].freeze

  def show
    @tabs = TABS
    @tab = params[:aba].presence_in(TABS) || TABS.first
    @entries = Nav.entries(owner_keys: Preference.current.number_keys)
  end
end
