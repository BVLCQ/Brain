# This configuration file will be evaluated by Puma. The top-level methods that
# are invoked here are part of Puma's configuration DSL. For more information
# about methods provided by the DSL, see https://puma.io/puma/Puma/DSL.html.
#
# Puma starts a configurable number of processes (workers) and each process
# serves each request in a thread from an internal thread pool.
#
# You can control the number of workers using ENV["WEB_CONCURRENCY"]. You
# should only set this value when you want to run 2 or more workers. The
# default is already 1. You can set it to `auto` to automatically start a worker
# for each available processor.
#
# The ideal number of threads per worker depends both on how much time the
# application spends waiting for IO operations and on how much you wish to
# prioritize throughput over latency.
#
# As a rule of thumb, increasing the number of threads will increase how much
# traffic a given process can handle (throughput), but due to CRuby's
# Global VM Lock (GVL) it has diminishing returns and will degrade the
# response time (latency) of the application.
#
# The default is set to 3 threads as it's deemed a decent compromise between
# throughput and latency for the average Rails application.
#
# Any libraries that use a connection pool or another resource pool should
# be configured to provide at least as many connections as the number of
# threads. This includes Active Record's `pool` parameter in `database.yml`.
# An update, or the switch of a restore, that did not finish (killed, power lost, logged out) is settled before anything
# else, before a database opens: by renames only, judged by the journal and the boot (spec/08 §5, spec/06 §6;
# lib/brain/updater/reconciliation.rb says how). What it cannot settle by renames is refused with a clean exit, so the
# service manager does not start it again and again; `brain open` then explains an update's in plain words.
# The demo runs the owner's release from a data folder of its own, so none of it is the demo's to settle.
installed_in = nil
if ENV["RAILS_ENV"] == "production" && !ENV["BRAIN_DATA_DIR"].to_s.empty? && ENV["BRAIN_DEMO"] != "1"
  require_relative "../lib/brain/updater/reconciliation"
  require_relative "../lib/brain/updater/restore/reconciliation"
  release = File.realpath(File.expand_path("..", __dir__))
  versions = File.dirname(release)
  if File.basename(versions) == "versions" && File.symlink?(File.join(File.dirname(versions), "current"))
    app_dir = File.dirname(versions)
    { "update" => Brain::Updater::Reconciliation, "restore" => Brain::Updater::Restore::Reconciliation }.each do |what, settling|
      begin
        result = settling.new(data_dir: ENV["BRAIN_DATA_DIR"], app_dir:, log: ->(line) { warn "brain: #{what}: #{line}" }).call
      rescue StandardError => error
        # A disk that refuses even the job's own file (ENOSPC, EIO) must not turn into a non-zero exit, which the service
        # manager answers by starting Brain again and again (spec/08 §5 rule 6, #270).
        warn "brain: not starting: the last #{what} could not be settled now (#{error.class}: #{error.message}); the next start tries again."
        exit 0
      end
      case result.action
      when :refused
        warn "brain: refusing to start: the last #{what} could not be settled by renames; look at #{File.join(ENV["BRAIN_DATA_DIR"], what)} (nothing was deleted)."
        exit 0
      when :waiting
        warn "brain: #{what == "update" ? "an update" : "a restore"} is swapping the folders right now; it starts Brain itself when it is done."
        exit 0
      when :retry
        warn "brain: not starting: the disk refused a rename of the last #{what} just now; the next start tries again (nothing was changed further)."
        exit 0
      when :rolled_back, :discarded, :forward
        warn "brain: the last #{what} was cut short: #{{ rolled_back: "went back to what was there before", discarded: "nothing had changed", forward: "it had finished, and stands" }[result.action]}."
      end

      # This Puma runs a version `current` no longer names (the switch went back): the service starts the one it names.
      exit 75 if result.changed? && File.realpath(File.join(app_dir, "current")) != release
    end
    installed_in = app_dir
  end
end

# An installed Brain keeps its SQLite files in <data>/storage/ (spec/01 §3); one from before issue #218 kept them at the
# data folder's root. Puma moves them before the app opens a database, while it is the one process that holds them.
if ENV["RAILS_ENV"] == "production" && !ENV["BRAIN_DATA_DIR"].to_s.empty?
  require_relative "../lib/brain/storage_location"
  Brain::StorageLocation.new(ENV["BRAIN_DATA_DIR"]).relocate!
end

threads_count = ENV.fetch("RAILS_MAX_THREADS", 3)
threads threads_count, threads_count

# Specifies the `port` and loopback host that Puma will listen on; default is 127.0.0.1:3000 (B-10).
port ENV.fetch("PORT", 3000), ENV.fetch("BINDING", "127.0.0.1")

# The heaviest body it takes: 1 GB, and 1 MB for what a form puts round its files. Puma writes a body to the disk before the app is asked
# anything, so without a cap any page open in the owner's browser could fill it, and be refused only afterwards (P10-01a). It is the most
# his own pages send: Documentos takes 1 GB of files at once, and its page refuses more before it sends them.
http_content_length_limit 1025 * 1024 * 1024

# The phone's own port, on this machine alone, which answers nothing until the owner turns a way to it on (ADR-0035).
require_relative "../lib/brain/phone_port"
if Brain::PhonePort.wanted?
  Puma::Plugins.register("phone_port", Brain::PhonePort::Plugin)
  plugin :phone_port
end

# Allow puma to be restarted by `bin/rails restart` command. The file it watches is the release's, so the owner's Brain's: a
# demo does not follow it.
plugin :tmp_restart unless ENV["BRAIN_DEMO"] == "1"

# Run the Solid Queue supervisor inside of Puma for single-server deployments.
plugin :solid_queue if ENV["SOLID_QUEUE_IN_PUMA"]

# Specify the PID file. Defaults to tmp/pids/server.pid in development.
# In other environments, only set the PID file if requested.
pidfile ENV["PIDFILE"] if ENV["PIDFILE"]

# The installed window's way to start a stopped Brain (Brain::Launcher::StartLink, spec/08 §3), registered each time the
# installed Brain starts: an update inside Brain runs no step of the installer. On a thread of its own, since the system's
# tools take their time, and a refusal changes nothing else. A release that `current` does not name registers nothing.
if installed_in
  after_booted do
    Thread.new do
      next unless File.realpath(File.join(installed_in, "current")) == File.realpath(File.expand_path("..", __dir__))

      instance = Brain::Launcher::Instance.new(env: ENV.to_h.merge("BRAIN_APP_DIR" => installed_in))
      Brain::Launcher::StartLink.new(instance, runner: Brain::Launcher::Runner.new).register
    rescue StandardError => error
      warn "brain: the window's address was not registered (#{error.class}: #{error.message})"
    end
  end
end
