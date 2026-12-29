# The pages extensions register (spec/11 §3, P2-12), inside the shell while their extension is on: the Core draws the
# page header, with the page's one h1 and its keys, and renders the extension's template with what its `with` answers.
# The owner's alone, like every page (#221). A record's code that names nothing is no page.
#
# While the extension is off its page is no page either (404), and in its place, and in that of its records' exact
# codes, the owner reads that the area is off, with Ligar (O-05). Nothing of the extension runs to say so.
class ExtensionPagesController < ApplicationController
  # A phone reads the pages of the extensions that are on (Q-144). The page of one that is off has Ligar, which is the computer's.
  def self.open_to_a_phone?(_action, params:, **) = ExtensionPage.find("/#{params[:path]}")&.on? == true

  def show
    @page = ExtensionPage.find(request.path)
    raise ActionController::RoutingError, "no extension page at #{request.path}" unless @page

    if @page.on?
      @model = @page.model(@asked = request.query_parameters)
      raise ActiveRecord::RecordNotFound, "no record #{@page.id} on #{request.path}" if @page.id && @model.nil?

      @listed = Extension.exists?(name: @page.extension, source: "catalog")
    else
      show_off
    end
  end

  private
    def show_off
      raise ActiveRecord::RecordNotFound, "no record #{@page.id} on #{request.path}" if @page.id && !@page.holds?(@page.id)

      @activation = Extension::Activation.new(@page.extension)
      @refusal, @immediate, @stored = @activation.refusal, @activation.immediate?, @page.stored
      render :off, status: :not_found
    end
end
