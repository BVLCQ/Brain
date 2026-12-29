# A pairing that waited when Brain stopped, or that came in a copy, is no longer good (ADR-0035 item 7). It is swept when the server
# starts; what the door settles once it knows its number is Brain::PhonePort::Plugin's.
Rails.application.config.after_initialize do
  if Brain::NativeExtensions.boot?
    begin
      Device.forget_pairing
    rescue ActiveRecord::ActiveRecordError => error
      Rails.error.report(error, handled: true)
    end
  end
end
