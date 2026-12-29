# Runs of ports no other test, in this process or in another, takes meanwhile: each run is a lane held by a lock until the test ends, all
# below the numbers the system hands out by itself (32768 on Linux, 49152 on a Mac), and off those of the services of this machine.
module FreePorts
  extend ActiveSupport::Concern

  LANE = 16
  LANES = (10_000...18_000).step(LANE).to_a.freeze

  included do
    teardown { @port_lanes&.each(&:close) }
  end

  # The first of LANE free ports in a row.
  def free_run
    LANES.shuffle.each do |first|
      lane = File.open(File.join(Dir.tmpdir, "brain-test-ports-#{first}.lock"), File::RDWR | File::CREAT, 0o600)
      next lane.close unless lane.flock(File::LOCK_EX | File::LOCK_NB)
      next lane.close unless (first...first + LANE).all? { |port| TCPServer.new("127.0.0.1", port).close.nil? rescue false }

      (@port_lanes ||= []) << lane
      return first
    end
    flunk "no run of free ports"
  end
end
