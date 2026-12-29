# What a combobox offers as the owner types (Form::Options): the list of options, drawn by the server so the aliases and
# the folding are the models' own. A page of the owner's, never a command: it only reads, for the form that asks.
class FormOptionsController < ApplicationController
  phone_pages :show

  # The longest text searched: a person's name (people.add's `name`). Anything longer is searched by its start, and is
  # nobody a "Nova pessoa" could add.
  QUERY_MAX = 200

  def show
    typed = params[:q].to_s.squish
    @source = params[:source]
    # A document's address (Ligar's picker) is longer than any name: read whole, and one past a link's cap by the one
    # character that says so, never cut into another address.
    @query = typed.first(@source == "originals" ? DocLink::REF_MAX + 1 : QUERY_MAX)
    @options = Form::Options.search(@source, @query, project: params[:project].to_s.first(QUERY_MAX).presence)
    @new_person = @source == "people" && @query.present? && typed.length <= QUERY_MAX && !Form::Options.known_person?(@query) &&
      helpers.within_reach?(people_path, :post)

    render layout: false
  end
end
