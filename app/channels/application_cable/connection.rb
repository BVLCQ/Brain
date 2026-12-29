# The live updates' socket (E-13, spec/01 §8) opens only on the owner's session: the encrypted `_brain_session` cookie
# the launcher's code set, decrypted by the session store and read the way Authentication reads it. The socket never
# passes through ApplicationController, so this is its own guard. Nothing else opens it: an agent's bearer token, a
# token in the address or an anonymous client is refused before any stream is subscribed. Every channel is Turbo's, or
# keeps its rule (OwnerPagesChannel): a stream is named and signed by the server, never taken from a param.
#
# At the phone's door it is a device's, and never that session's. `phone` is the device's id, by which taking it away closes the
# socket (Device::Access). The heartbeat asks again, for what ends with nobody there to close it: 30 days, or the way.
module ApplicationCable
  class Connection < ActionCable::Connection::Base
    identified_by :phone

    def connect
      if (visit = env[PhonePortGuard::VISIT])
        reject_unauthorized_connection unless visit.device&.let_in?
        self.phone = visit.device.id
      else
        reject_unauthorized_connection unless request.session[:owner] == true
      end
    end

    def beat
      phone_out? ? close(reason: ActionCable::INTERNAL[:disconnect_reasons][:remote], reconnect: false) : super
    end

    private
      def phone_out?
        phone && Rails.application.executor.wrap { Phone::Way.open.nil? || !Device.find_by(id: phone)&.let_in? }
      end
  end
end
