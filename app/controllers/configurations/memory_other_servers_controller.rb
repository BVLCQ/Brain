# The press that sends the memory to a server that is not Brain's, and the one that brings it back (P5-14, P-25; spec/05 §1b). Neither is
# a command: where his texts go is his alone to say, in person (Memory::OtherServer, MemorySetup::Elsewhere), so no agent, relaying him or
# not, and no phone has a way in. What he typed comes in `memory_server`, a group the log keeps nothing of. A refusal of the address or of
# the test is drawn where he pressed, with the form as he left it.
class Configurations::MemoryOtherServersController < Configurations::MemoryController
  include RefusedOnPage, MemoryChange

  def create
    server, before, late = other_server, MemorySetup.current, told_of_the_last
    server.use(params.dig(:memory_server, :proof))

    told = t("configurations.memory_other_servers.create.#{before.server_url == server.url ? "key_changed" : "done"}", host: server.host)
    redirect_to settings_memory_path, status: :see_other, notice: [ told, (late unless before.server_url == server.url) ].compact.join(" ")
  rescue Brain::Error::Validation => refusal
    draw_result(server, refusal: refusal.message, status: :unprocessable_content)
  end

  def destroy
    host, late = MemorySetup.current.server_host, told_of_the_last
    Memory::OtherServer.leave

    redirect_to settings_memory_path, status: :see_other, notice: ([ t("configurations.memory_other_servers.destroy.done", host:), late ].compact.join(" ") if host)
  end

  private
    def other_server
      typed = params.expect(memory_server: %i[ address secret ])
      Memory::OtherServer.new(address: typed[:address], key: typed[:secret])
    end

    # The test's own region alone, so the fields stay as he typed them, the key too, which is never drawn.
    def draw_result(server, answer: nil, refusal: nil, status: :ok)
      result = { server:, answer:, refusal: }

      respond_to do |format|
        format.turbo_stream { render turbo_stream: turbo_stream.replace("other_server_result", partial: "configurations/memory/where_result", locals: { setup: MemorySetup.current, **result }), status: }
        format.html do
          load_page
          @opened, @result = "outro", result
          render "configurations/memory/show", status:
        end
      end
    end
end
