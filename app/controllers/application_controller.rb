class ApplicationController < ActionController::Base
  include Authentication
  include Commandable

  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  before_action :set_shell, if: :framed?
  before_action :read_extension_views

  private
    # The extensions' own views, which the Core renders in its pages, blocks, tabs and panels (spec/11 §3, P2-12).
    def read_extension_views
      resolvers = Brain::Extensions.registry.view_resolvers
      append_view_path(resolvers) if resolvers.any?
    end

    # The frame around the owner's pages (spec/04 §3), built here so the layout never queries. A Turbo Frame answer and
    # a page outside the session get none.
    def set_shell
      @shell = Shell.new(path: request.path)
    end

    def framed?
      request.format.html? && !turbo_frame_request? && Current.presence == "owner"
    end
end
