# The live updates' socket (E-13, spec/01 §8) opens only on the owner's session: the encrypted `_brain_session` cookie
# the launcher's code set, decrypted by the session store and read the way Authentication reads it. The socket never
# passes through ApplicationController, so this is its own guard. Nothing else opens it: an agent's bearer token, a
# token in the address or an anonymous client is refused before any stream is subscribed. Every channel is Turbo's, or
# keeps its rule (OwnerPagesChannel): a stream is named and signed by the server, never taken from a param.
module ApplicationCable
  class Connection < ActionCable::Connection::Base
    def connect
      reject_unauthorized_connection unless request.session[:owner] == true
    end
  end
end
