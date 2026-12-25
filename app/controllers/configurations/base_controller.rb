# Configurações' sections (spec/04 §4), each a read-only page in the settings layout, with its own entry of
# Nav.settings (the Core's sections, then the panels of the extensions that are on) marked in the menu. P3-13 adds the
# writes (B-12), each in its section's own controller.
class Configurations::BaseController < ApplicationController
  layout "settings"

  before_action :set_setting

  private
    def set_setting
      @settings = Nav.settings
      @setting = Nav.current_setting(request.path, settings: @settings)
    end

    # Where a write sends the owner back: the step of the setup whose form sent it, and nowhere else it may name, or the
    # section's own page.
    def back_to(section)
      Setup::Step.address(params[:return_to]) || section
    end
end
