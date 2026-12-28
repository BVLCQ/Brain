# The dialogs that open over Configurações › Extensões, and what their refusal comes back to: the installed list under them, or
# the natives' screen for one of those.
module OverExtensions
  extend ActiveSupport::Concern

  private
    def set_list
      @list = Extension::InstalledList.new(review_queue: @shell&.review_queue)
      @officials, @others = @list.officials_by_category, @list.others
      @developer_mode = Preference.current.developer_mode
      @running = Extension::Natives.running
      @asides = Extension::Shelf.asides
    end

    def set_natives
      @developer_mode = Preference.current.developer_mode
      @natives = Extension::Natives.list
      @running = Extension::Natives.running
    end
end
