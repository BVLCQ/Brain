# The pages extensions register (spec/11 §3, P2-12), inside the shell while their extension is on: the Core draws the
# page header, with the page's one h1 and its keys, and renders the extension's template with what its `with` answers.
# The owner's alone, like every page (#221). A page of an extension that is off, or a record's code that names nothing,
# is no page.
class ExtensionPagesController < ApplicationController
  def show
    @page = ExtensionPage.find(request.path)
    raise ActionController::RoutingError, "no extension page at #{request.path}" unless @page&.on?

    @model = @page.model
    raise ActiveRecord::RecordNotFound, "no record #{@page.id} on #{request.path}" if @page.id && @model.nil?
  end
end
