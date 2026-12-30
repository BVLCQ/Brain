# Local security (spec/01 §8). Brain binds 127.0.0.1 (config/puma.rb); here only loopback names reach it, and only its
# own pages may call it, which refuses DNS rebinding and cross-site calls.

# Refuses a request whose Origin is not the app's own. A request without an Origin (an agent, the CLI, a same-origin
# GET) passes: the browser attaches one to every cross-site call it makes on a page's behalf. The scheme is not
# compared, because a TLS-terminating proxy (the preview's) makes the app's own scheme unreliable.
class ForeignOriginGuard
  def initialize(app)
    @app = app
  end

  def call(env)
    request = ActionDispatch::Request.new(env)

    if request.origin.nil? || same_origin?(request.origin, request.raw_host_with_port)
      @app.call(env)
    else
      [ 403, { "content-type" => "text/plain" }, [] ]
    end
  end

  private
    def same_origin?(origin, host)
      origin = URI.parse(origin)
      own = URI.parse("#{origin.scheme}://#{host}")

      origin.host.present? && origin.host.casecmp?(own.host) && origin.port == own.port
    rescue URI::Error
      false
    end
end

# Refuses a JSON body over 4 MiB unread (P10-01a): Rails parses the whole of it before a controller asks who calls, so anybody on this
# computer could hold a thread and the memory with one. `/mcp` keeps the same number itself, in its own protocol. A form's own
# cap is Rack's (4 MiB; its files go to the disk), and no body at all passes the server's (config/puma.rb).
class HeavyJsonGuard
  MAX = 4.megabytes

  def initialize(app)
    @app = app
  end

  # The server has read a body in chunks by now, and says its length.
  def call(env)
    if env["CONTENT_LENGTH"].to_i > MAX && Mime[:json] == Rack::MediaType.type(env["CONTENT_TYPE"]) && env["PATH_INFO"] != "/mcp"
      error = Brain::Error::Usage.new(I18n.t("brain.errors.body_too_large"))
      [ 413, { "content-type" => "application/json; charset=utf-8" }, [ { ok: false, error: error.to_h }.to_json ] ]
    else
      @app.call(env)
    end
  end
end

# Sends the session cookie only when the request changed the session. Rails sends it with every answer, as it was when the
# request came in; so the preview of what the owner had just typed, sent before his save and answered after it, put the
# session from before the save back, and the save's toast, which rides the session with its Desfazer, was gone (#104).
class ChangedSessionStore < ActionDispatch::Session::CookieStore
  private
    def commit_session?(request, session, options)
      super && (options[:renew] || session.to_hash != get_cookie(request))
    end
end

# Hands what the phone's listener accepted to the phone's door, before anything else reads the request (ADR-0035 items 2 and 3).
class PhonePortGuard
  # Where the door leaves who came in, for Rails: a name no header can have.
  VISIT = "brain.phone"

  def initialize(app)
    @app = app
  end

  def call(env)
    Brain::PhonePort.accepted?(env) ? Phone::Door.new(env, @app).call : @app.call(env)
  end
end

Rails.application.configure do
  config.middleware.insert_before 0, PhonePortGuard

  # The whole loopback block (/8), written from its first address so no other address is spelled out in the code.
  config.hosts = [ "localhost", IPAddr.new("127.0.0.1").mask(8), IPAddr.new("::1") ]

  # The preview's own names live only in its environment (ADR-0009 §7), behind the preview switch, never in an install.
  config.hosts += ENV.fetch("BRAIN_PREVIEW_HOSTS", "").split(",").map(&:strip).compact_blank if config.x.preview

  # The deploy check reaches /up and /release by the container's address; neither page shows anything of the owner.
  # A phone's request comes by a name of its own, which its door has already compared with the one address there is (Phone::Door).
  config.host_authorization = { exclude: ->(request) { request.path.in?(%w[ /up /release ]) || request.env.key?(PhonePortGuard::VISIT) } }

  config.middleware.insert_after ActionDispatch::HostAuthorization, ForeignOriginGuard
  config.middleware.insert_after ForeignOriginGuard, HeavyJsonGuard

  # The live updates' socket (/cable) passes through the guard above like every request, and Action Cable's own Origin
  # check stays on behind it, as a second layer that compares the scheme too: the app's own pages pass it, http on the
  # installed app's loopback and https on the preview, whose TLS its proxy ends and `assume_ssl` restores. The socket
  # itself opens on the owner's session only (ApplicationCable::Connection).

  # The owner's session: signed and encrypted, out of reach of scripts, and never sent on a cross-site request.
  # Cookies ignore ports, so each demo, on another port of this address, has a name of its own: with one name, opening it would
  # sign the owner out of his Brain, or out of another demo that is open (an extension's preview beside his agent's). The name is of
  # the demo's folder and does not say it. The browser forgets it when the demo must have ended (Brain::Demo::Supervisor::LIFETIME),
  # or every demo of a day would be sent with each request.
  # The owner's own outlives the browser (B-19): his app's window opens signed in, with no other icon first. 400 days is the most Chrome
  # keeps a cookie, counted from the last answer that changed the session.
  demo = Digest::SHA256.hexdigest(File.basename(File.dirname(ENV["BRAIN_DATA_DIR"].to_s))).first(12) if config.x.demo
  config.session_store ChangedSessionStore, httponly: true, same_site: :strict,
    **(demo ? { key: "_brain_demo_session_#{demo}", expire_after: 4.hours } : { key: "_brain_session", expire_after: 400.days })
end
