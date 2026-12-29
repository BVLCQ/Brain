# Configurações' sections (spec/04 §4), each a read-only page in the settings layout, with its own entry of
# Nav.settings (the Core's sections, then the panels of the extensions that are on) marked in the menu. P3-13 adds the
# writes (B-12), each in its section's own controller.
class Configurations::BaseController < ApplicationController
  layout "settings"

  before_action :set_setting

  private
    # The menu's section. A form that the command's schema refuses is drawn before this has run, so a page with a form over it
    # (`render_page`) asks for it again; it never runs before the refusal of who may not read.
    def set_setting
      @settings = Nav.settings
      @setting = Nav.current_setting(request.path, settings: @settings)
    end

    # The owner's page never states a provenance (a browser cannot assert it); an agent's comes with its call.
    def agent_provenance
      Current.presence == "owner" ? {} : params.permit(:prov, :source).to_h.symbolize_keys.compact_blank
    end

    # Where a write sends the owner back: the step of the setup, or the page of an extension that is on, whose form sent it, and
    # nowhere else it may name, or the section's own page.
    def back_to(section)
      Setup::Step.address(params[:return_to]) || Brain::Extensions.slots(:page).map { it.attributes[:path] }.find { it == params[:return_to] } || section
    end
end
