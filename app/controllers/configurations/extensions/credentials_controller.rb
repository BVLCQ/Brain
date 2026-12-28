# An extension's own key (R8, P7-03b), write-only: he pastes it on the extension's network dialog, for the one host its manifest
# names, and nothing answers it back, not the page, the event, a refusal or the log (`credential` is a filtered parameter).
class Configurations::Extensions::CredentialsController < Configurations::BaseController
  include OverNetwork

  before_action :set_extension

  def update
    @extension.give_key(params.expect(credential: [ :secret ])[:secret])
    back_with "key_kept", host: @extension.key_host
  end

  def destroy
    host = @extension.key_hosts.to_sentence
    @extension.take_key
    back_with "key_gone", host:
  end

  private
    def set_extension
      @extension = Extension.find_by!(name: params[:extension_name])
      raise ActiveRecord::RecordNotFound if @extension.key_hosts.none?
    end
end
