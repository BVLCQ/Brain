# The Servidor card's body (P5-10b, spec/05 §7), read on its own so the page never waits: the server's state as the
# health check answered it, its own version, the loopback address Brain started it at, and when the image it runs is
# not the one this Brain pins, the two short digests (P5-10h: what Atualizar's dialog says) — the runtime state's
# record. A server too old to start is said to be, with the way out, and so are the volumes a memory started over left behind (#406).
# It shows what is, and decides nothing: the port repair's offering stays Saúde's (Q-46). Only reads, the
# owner's on both faces.
class Configurations::MemoryServersController < Configurations::BaseController
  include AsksMemoryProvider

  def show
    overview = Memory::Overview.new
    @server = overview.server
    @port = port
    @version = (version if @server.state == :up)
    @versions = versions
    @setup_of_it = MemorySetup.current.leaving.server
    @too_old = @server.state == :down && !Memory.elsewhere? && Memory::Renewal.due?
    @left = Memory::Runtime.new.left_volumes

    respond_to do |format|
      format.html
      format.json do
        render json: { ok: true, data: { state: @server.state, value: @server.value, port: @port, version: @version, versions: @versions, setup: @setup_of_it, too_old: @too_old, left: @left },
          summary: @server.note }
      end
    end
  end

  private
    # Whether it is this computer's server that the card is about.
    def here? = Memory.mode != "none" && !Memory.elsewhere?

    # The address Brain started the server at, its own record — never an ask of the machine (spec/05 §1: the state).
    def port
      here? ? Memory::Runtime.new.state.port : nil
    end

    # The two versions when they differ: the image the state records (what the server runs) and the file's pin, as short
    # digests; nil when they are the same, or the state names none (this Brain never started the server).
    def versions
      image = here? ? Memory::Runtime.new.state.image : nil
      return if image.blank? || image == Memory::Runtime::Compose::PINNED_IMAGE

      { now: Memory::Runtime.short_image(image), pinned: Memory::Runtime.short_image(Memory::Runtime::Compose::PINNED_IMAGE) }
    end

    # The server's own word on what it is; nothing when it does not answer (the state's words cover that card).
    # The provider is read once: this card is a frame a page asks for late, and one switched off between two reads
    # is no error of the card's.
    def version
      provider = Memory.provider
      return if provider.nil?

      Memory::Provider.of(provider).version
    rescue Brain::Extensions::MemoryProvider::Unavailable
      nil
    end
end
