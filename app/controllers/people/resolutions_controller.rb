# Who a name is (`people.resolve`, spec/03 §5): the one person a name, another name or an e-mail answers to, by the resolver every
# person field uses (Person::Resolvable). Several answer `ambiguous` with the candidates and nobody `not_found`, "Não consta":
# it never guesses and never adds anyone. A read, for an agent about to mention somebody.
class People::ResolutionsController < ApplicationController
  # An e-mail is the longest of them.
  command "people.resolve", on: :show, kind: :read, ui: false, params: { who: { type: :string, required: true, max: 320 } }, example: { who: "Mari-demo" }

  def show
    @person = Person.resolve(params[:who])
  rescue Brain::Error::NotFound
    raise Brain::Error::NotFound, t("people.resolutions.show.not_found", who: params[:who])
  end
end
