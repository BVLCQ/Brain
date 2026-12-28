# Local embeddings (Q-03, spec/05 §1 and §3, P0-05 §4): LM Studio's headless runtime (`llmster`) serving `bge-m3` on
# loopback, where Hindsight's container reaches it. Brain installs it with LM Studio's own script (pinned, fed from
# memory), downloads the model with `lms get` and starts the server with `lms server start`.
#
# LM Studio may already be there, the desktop app or a daemon the owner runs for other things: an LM Studio that already
# serves the model is used as it is, read only. Brain never stops its server, never unloads a model and never restarts it,
# whoever started it.
class Memory::Runtime::LmStudio
  MODEL = "text-embedding-bge-m3"
  PORT = 1234
  MODELS_URL = "http://127.0.0.1:#{PORT}/v1/models"

  def initialize(runtime)
    @runtime = runtime
  end

  def lms
    @runtime.machine.home.join(".lmstudio/bin/lms").to_s
  end

  def installed?
    @runtime.machine.executable?(lms)
  end

  # The models the server lists, or nil when no server answers. A call to loopback: nothing leaves the machine, and the
  # egress register lists it as local.
  def served_models
    response = Outbound.request("memory.embeddings", MODELS_URL, payload_class: "none")
    if response.is_a?(Net::HTTPSuccess)
      Array(JSON.parse(response.body.to_s)["data"]).filter_map { it["id"] if it.is_a?(Hash) }
    end
  rescue Timeout::Error, SystemCallError, SocketError, IOError, JSON::ParserError, NoMethodError
    nil
  end

  def serving?
    !served_models.nil?
  end

  def serving_model?
    served_models.to_a.include?(MODEL)
  end

  def downloaded?
    installed? && (listed = @runtime.run(lms, "ls", timeout: 60)).ok? && listed.out.include?(MODEL)
  end

  # Whether the model is in memory now, read from `lms ps`: asking the server for an embedding would load it.
  def loaded?
    installed? && (listed = @runtime.run(lms, "ps", timeout: 30)).ok? && listed.out.include?(MODEL)
  end

  def install
    @runtime.run! "/bin/bash", "-s", "--", "--no-modify-path", stdin: @runtime.installer.script("lm_studio"), timeout: 1_800,
      failure: :lm_studio_missing
  end

  def download
    @runtime.run! lms, "get", MODEL, "--yes", timeout: 3_600, failure: :model_missing
  end

  # Starts the server and waits for it to answer; a daemon it wakes keeps running after the command ends, so nobody
  # reads its output.
  def start
    @runtime.run lms, "server", "start", timeout: 120, output: false
  end
end
