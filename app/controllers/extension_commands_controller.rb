# The one door of the commands extensions register (spec/11 §3, P3-02). It declares nothing itself: the command a request
# names is the registry's, built as a Declaration like a Core command's, so Commandable checks the token's scope, the
# voice (Autonomy::Policy) and the params against the schema exactly as it does for a controller's own. There is no second
# path. While the extension is off the command is no command (O-05): `not_found`, before anything is read.
class ExtensionCommandsController < ApplicationController
  allow_agent_access only: :call

  def call
    respond_to do |format|
      format.json do
        @data = served.call(@checked_params.deep_dup)
        @summary = served.declaration.summary
        render layout: "command"
      end
    end
  end

  private
    def served
      @served ||= ExtensionCommand.find(request.request_method, "/#{request.path_parameters[:path]}")
    end

    def declared_command = served&.declaration

    # The extension that is off has no command to authorize: it is not found, whoever asks (the token's scope tells
    # nothing about a command that is not there).
    def authorize_command
      raise ActiveRecord::RecordNotFound, "no command at #{request.path}" unless served&.on?

      super
    end
end
