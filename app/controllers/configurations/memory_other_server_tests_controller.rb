# Testar (P5-14, spec/05 §1b): asks the address he typed what it is, with nothing of his in the call, and draws what it answered. With
# `again`, the server in force is asked instead (Testar de novo), and what it says is noted for Saúde as the watch would. In person, as the press
# that follows it.
class Configurations::MemoryOtherServerTestsController < Configurations::MemoryOtherServersController
  def create
    return look_again if params[:again]

    server = other_server
    draw_result(server, answer: server.test)
  rescue Brain::Error::Validation => refusal
    draw_result(server, refusal: refusal.message, status: :unprocessable_content)
  end

  private
    def look_again
      setup = MemorySetup.current
      setup.refuse_unless_in_person(:server_chosen)
      return redirect_to(settings_memory_path, status: :see_other) unless setup.elsewhere?

      Memory::OtherServer.watch
      trouble = Memory::OtherServer::Standing.new(setup:).to_s
      told = trouble ? { alert: t("configurations.memory_other_server_tests.create.still", trouble:) } : { notice: t("configurations.memory_other_server_tests.create.well", host: setup.server_host) }
      redirect_to settings_memory_path, status: :see_other, **told
    end
end
