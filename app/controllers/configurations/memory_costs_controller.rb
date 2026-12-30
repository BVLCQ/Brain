# The cost of the month (spec/05 §7, P5-09): the "Custo do mês" card of Memória, loaded on its own as a Turbo Frame so
# the page never waits for the memory server, and the same reading as a command (spec/03 `memory.cost`) for every
# presence, as it only reads. The number is the model's (Memory::CostMeter): usage the server recorded, times the
# provider's measured price, with a row that has no price saying so.
class Configurations::MemoryCostsController < Configurations::BaseController
  include AsksMemoryProvider

  command "memory.cost", on: :show, kind: :read, ui: true, example: {}

  def show
    @setup = MemorySetup.current
    @leaving = @setup.leaving
    @meter = Memory::CostMeter.new(setup: @setup)

    respond_to do |format|
      format.html
      format.json
    end
  end
end
