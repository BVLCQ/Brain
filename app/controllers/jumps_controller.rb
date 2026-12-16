# The jump menu's results (⌘K, E-04): the dialog in the shell asks here as the owner types, and shows the answer in its
# results frame. Opened on its own, the same list is a page.
class JumpsController < ApplicationController
  def show
    @results = JumpMenu.new(params[:q]).results
  end
end
