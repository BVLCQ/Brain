# The store under a dialog of its own, or by itself: the entries as they were last read, and the extensions that ship with Brain.
module OverStore
  extend ActiveSupport::Concern

  private
    def set_store
      officials = Extension::InstalledList.new(review_queue: @shell&.review_queue).cards.select(&:official?)
      @store = Extension::Store.new(officials, query: params[:q], category: params[:categoria])
      @running = Extension::Natives.running
    end
end
