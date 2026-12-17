# A native local extension that leaves a process of its own running, holding the check's output, then loads fine
# (test only). The process writes its pid where the test looks.
pid = Process.spawn("sleep", "300", out: $stdout, err: $stderr)
File.write(ENV.fetch("NETO_PID_FILE"), pid.to_s)

module FornoNeto
  class Engine < ::Rails::Engine
    isolate_namespace FornoNeto

    def self.register_points(ext)
    end
  end
end
