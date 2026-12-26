# bin/brain-demo's `supervise` with the demo's Brain stood in for by brain.rb: `ruby supervise.rb <folder> <behaviour> <seconds>`.
# It writes what it was told (`told-supervisor.json`), takes a secret of its own to keep from its children, and writes each
# signal it sends and each child it reaps, in order (`signals`), in the folder's parent.
require_relative "../../../../lib/brain/demo/supervisor"

folder, behaviour, lifetime = Brain::Demo::Folder.new(ARGV[0]), ARGV[1], ARGV[2].to_f
File.write(folder.path.dirname.join("told-supervisor.json"), JSON.generate(ENV.to_h))
ENV["SUPERVISOR_TOKEN"] = "segredo"
trace = folder.path.dirname.join("signals").to_s
Process.singleton_class.prepend(Module.new do
  define_method(:kill) { |signal, pid| File.write(trace, "kill #{pid.abs}\n", mode: "a") if signal != 0; super(signal, pid) }
  define_method(:wait2) { |pid| super(pid).tap { File.write(trace, "reap #{pid}\n", mode: "a") } }
end)

# A disk with no room for a word, until the demo's data is gone (`disk-full`) or for good (`disk-stays-full`), from the content on;
# and one that lets nothing be deleted (`will-not-go`).
Brain::Demo::Folder.prepend(Module.new do
  define_method(:say) do |**status|
    @full ||= behaviour.start_with?("disk-") && status[:step] == "content"
    raise Errno::ENOSPC if @full && (behaviour == "disk-stays-full" || data.exist?)
    super(**status)
  end
  define_method(:delete) { |**options| behaviour == "will-not-go" ? raise(Errno::EIO) : super(**options) }
end)

IO.for_fd(Brain::Demo::Leash::LOCK_FD, autoclose: false).close_on_exec = true
Brain::Demo::Supervisor.new(folder, up: ->(port) { File.exist?(folder.data.join("up-#{port}")) }, port_free: ->(_) { true }, lifetime:,
  program: [ RbConfig.ruby, File.expand_path("brain.rb", __dir__), behaviour ]).call
