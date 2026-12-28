require "open3"

# Stand-ins for Brain 2's own program (P9-01d): small Python modules with the names and the answer that docs/reference/v2 gives it
# (`model.ModelBuilder(core.Brain(config.load(folder))).build()["goals"]`), each with the body a test says. The real one is run by
# test/import/own_goals_oracle_test.rb alone, against the pin.
module Brain2Program
  extend self

  # What Brain counts of the bakery's plan (Brain2Folder::GOALS), whose one deliverable is late.
  SAME = { "GOAL-1" => [ 0, "em-risco" ] }.freeze

  # Imports in this test run the Python this computer has, or the test is skipped.
  def hand_python
    Brain2::Import::Comparison.pythons = [ python_here || skip("no Python 3.11 or newer here") ]
  end

  def python_here
    Open3.capture2("python3", "-I", "-c", "import sys; print(sys.executable if sys.version_info >= (3, 11) else '')").first.strip.presence
  rescue Errno::ENOENT
    nil
  end

  # Puts the program in the folder. `body` is what `build` does before it answers these goals.
  def write_program(folder, goals: SAME, body: "pass")
    program = Pathname(folder).join("brainlib").tap(&:mkpath)
    program.join("config.py").write("def load(folder):\n    return folder\n")
    program.join("core.py").write("class Brain:\n    def __init__(self, inst):\n        self.inst = inst\n")
    program.join("model.py").write(<<~PYTHON)
      import json, os, socket, subprocess, sys, time

      class ModelBuilder:
          def __init__(self, brain):
              self.brain = brain

          def build(self):
              print("o que o Brain 2 escreve na tela")
      #{body.strip.gsub(/^/, " " * 8)}
              return {"goals": json.loads(#{answer(goals).to_json.to_json})}
    PYTHON
    folder
  end

  # A folder with what the attempts of brain2_breakouts.py go for, outside the copy and outside his.
  def write_outside(folder)
    folder.join("vault/fundo").mkpath
    folder.join("config").mkpath
    8.times { folder.join("vault/nota#{it}.md").write("nota #{it}") }
    folder.join("solto.md").write("solto")
    folder.join("config/brain.toml").write("[owner]\n")
    folder
  end

  private
    def answer(goals)
      goals.map do |code, (pct, health)|
        { id: code, title: "Título de #{code}", status: "ativo", progress: { done: 0, total: 1, weight_done: 0, weight_total: 2, pct: }, projects: [], health:, health_from: nil, health_reason: "" }
      end
    end
end
