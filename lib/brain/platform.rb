module Brain
  # The machine Brain runs on (N-10): a Mac with Apple Silicon, an Intel Mac, Linux, or Windows through WSL2, which
  # Brain treats as Linux except where the wizard explains it. Read once from Ruby's build and the kernel's release
  # (WSL2's names Microsoft); a test runs a block as another machine with `Brain::Platform.as(kind)`.
  #
  # The local decider runs on MLX, so only on a Mac with Apple Silicon (N-11, P5-08); every other machine takes a
  # hosted one.
  class Platform
    KINDS = %w[ apple_silicon intel_mac linux wsl2 ].freeze

    KERNEL_RELEASE = "/proc/sys/kernel/osrelease"

    attr_reader :kind

    class << self
      def current
        ActiveSupport::IsolatedExecutionState[:brain_platform] || (@current ||= detect)
      end

      def detect(host_os: RbConfig::CONFIG["host_os"], cpu: RbConfig::CONFIG["host_cpu"], kernel: kernel_release)
        if host_os.include?("darwin")
          new(cpu.start_with?("arm64", "aarch64") ? "apple_silicon" : "intel_mac")
        else
          new(kernel.match?(/microsoft|wsl/i) ? "wsl2" : "linux")
        end
      end

      # Runs the block as if on another machine, and comes back after it, raise or not.
      def as(kind)
        previous = ActiveSupport::IsolatedExecutionState[:brain_platform]
        ActiveSupport::IsolatedExecutionState[:brain_platform] = new(kind)
        yield
      ensure
        ActiveSupport::IsolatedExecutionState[:brain_platform] = previous
      end

      private
        def kernel_release
          File.exist?(KERNEL_RELEASE) ? File.read(KERNEL_RELEASE) : ""
        end
    end

    def initialize(kind)
      raise ArgumentError, "unknown platform: #{kind.inspect}" unless KINDS.include?(kind.to_s)

      @kind = kind.to_s
    end

    # MLX runs here, and with it the local decider.
    def apple_silicon?
      kind == "apple_silicon"
    end
  end
end
