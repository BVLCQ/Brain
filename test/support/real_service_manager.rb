require "pty"

# This computer may have a real Brain, whose login service has the very name every Brain's has: no test asks the real
# launchd or systemd for anything (P8-04f). Every way this process has to start a program refuses them, by any word of the
# command line, so `env launchctl` and `sh -c "launchctl …"` are refused as well; a test that needs an answer hands over a
# FakeLauncherRunner. What a child process starts by itself is out of its sight: the tests that run the installer, bin/brain
# or bin/brain-updater give it a PATH whose launchctl and systemctl are stubs.
class RealServiceManager < StandardError
  NAMED = %r{(\A|[\s/;&|("'`])(launchctl|systemctl)(?=\z|[\s;&|)"'`])}

  def self.refuse(words)
    asked = words.flatten.grep(String).find { it.b.match?(NAMED) }
    raise self, "a test asked this computer's service manager: #{asked}" if asked
  end

  # Puts the refusal before the program starts, in each of `ways` of `place`.
  def self.guard(place, *ways, visibility: :public)
    place.prepend(Module.new do
      ways.each do |way|
        define_method(way) do |*words, **options, &block|
          RealServiceManager.refuse(words)
          super(*words, **options, &block)
        end
        send(visibility, way)
      end
    end)
  end
end

# The launcher's runner starts its programs by Process.spawn, and Open3 by Kernel's.
RealServiceManager.guard Process.singleton_class, :spawn, :exec
RealServiceManager.guard IO.singleton_class, :popen
RealServiceManager.guard Kernel, :spawn, :system, :exec, :`, visibility: :private
RealServiceManager.guard Kernel.singleton_class, :spawn, :system, :exec, :`
RealServiceManager.guard PTY.singleton_class, :spawn, :getpty
