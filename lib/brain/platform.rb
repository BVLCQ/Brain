module Brain
  # The machine Brain runs on (N-10): a Mac with Apple Silicon, an Intel Mac, Linux, or Windows through WSL2, which
  # Brain treats as Linux except where the wizard explains it. Read once from Ruby's build and the kernel's release
  # (WSL2's names Microsoft); a test runs a block as another machine with `Brain::Platform.as(kind)`.
  #
  # The local decider runs on MLX, so only on a Mac with Apple Silicon (N-11, P5-08); every other machine takes a
  # hosted one.
  #
  # A Ruby built for Intel also runs on Apple Silicon, through Rosetta, so its word is not enough: macOS is asked, as
  # script/install asks it. A Mac that does not say what it has is of the kind Ruby says, and nobody calls it an Intel Mac
  # (`intel_mac?`, P5-12): what is refused for the processor is refused only when it is known.
  class Platform
    KINDS = %w[ apple_silicon intel_mac linux wsl2 ].freeze

    KERNEL_RELEASE = "/proc/sys/kernel/osrelease"

    SYSCTL = "/usr/sbin/sysctl"
    # Each is 1 on Apple Silicon alone: the first for a process under Rosetta, the second for any.
    APPLE_SILICON_SAYS = %w[ sysctl.proc_translated hw.optional.arm64 ].freeze
    INTEL = /\A(?:x86_64|amd64|i[3-6]86)/

    attr_reader :kind

    class << self
      def current
        ActiveSupport::IsolatedExecutionState[:brain_platform] || (@current ||= detect)
      end

      def detect(host_os: RbConfig::CONFIG["host_os"], cpu: RbConfig::CONFIG["host_cpu"], kernel: kernel_release, under: method(:apple_silicon_under?))
        if host_os.include?("darwin")
          mac(cpu.to_s, under)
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
        def mac(cpu, under)
          if cpu.start_with?("arm64", "aarch64") || (silicon = under.call)
            new("apple_silicon")
          else
            new("intel_mac", told: silicon == false && cpu.match?(INTEL))
          end
        end

        # What macOS says of the processor under an Intel Ruby: whether it is Apple's, or nil when it cannot be asked. An Intel
        # Mac does not know the names, and answers nothing.
        def apple_silicon_under?
          IO.popen([ SYSCTL, "-n", *APPLE_SILICON_SAYS, in: File::NULL, err: File::NULL, close_others: true ], &:read).split.include?("1")
        rescue SystemCallError
          nil
        end

        def kernel_release
          File.exist?(KERNEL_RELEASE) ? File.read(KERNEL_RELEASE) : ""
        end
    end

    def initialize(kind, told: true)
      raise ArgumentError, "unknown platform: #{kind.inspect}" unless KINDS.include?(kind.to_s)

      @kind, @told = kind.to_s, told
    end

    # MLX runs here, and with it the local decider.
    def apple_silicon?
      kind == "apple_silicon"
    end

    # A Mac known to have an Intel processor, which LM Studio does not support (MemorySetup.unsupported).
    def intel_mac?
      kind == "intel_mac" && @told
    end
  end
end
