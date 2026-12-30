# Celular (N-14, the owner's pick A of `celular`): the way his phone reaches this Brain by, the pairing, and his phones. A code may be on
# it, so no cache keeps a copy of it. While one waits, the page asks for its JSON: a signature that changes when the phone answers, so it
# goes on by itself with the live connection down too.
class Configurations::PhonesController < Configurations::BaseController
  def show
    response.headers["Cache-Control"] = "no-store"
    @phones = Configurations::Phones.new(asked: params[:caminho])

    respond_to do |format|
      format.html
      format.json { render json: { data: { signature: @phones.signature } } }
    end
  end
end
