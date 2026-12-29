require "test_helper"

# The machine Brain runs on (N-10, P5-08): a Mac with Apple Silicon, an Intel Mac, Linux, or Windows through WSL2, read
# from Ruby's build and the kernel's release, and set by hand in tests.
class Brain::PlatformTest < ActiveSupport::TestCase
  test "tells the four machines apart" do
    {
      [ "darwin25", "arm64", "" ] => "apple_silicon",
      [ "darwin25", "aarch64", "" ] => "apple_silicon",
      [ "darwin25", "x86_64", "" ] => "intel_mac",
      [ "linux-gnu", "x86_64", "6.8.0-49-generic" ] => "linux",
      [ "linux-gnu", "aarch64", "6.8.0-49-generic" ] => "linux",
      [ "linux-gnu", "x86_64", "5.15.167-microsoft-standard-WSL2" ] => "wsl2"
    }.each do |(host_os, cpu, kernel), kind|
      assert_equal kind, Brain::Platform.detect(host_os:, cpu:, kernel:, under: -> { false }).kind, [ host_os, cpu, kernel ].inspect
    end
  end

  # An Intel Ruby runs on Apple Silicon too, through Rosetta (P5-12): macOS is asked, as script/install asks it.
  test "calls an Intel Mac only one that is known to be" do
    {
      [ "darwin25", "x86_64", false ] => [ "intel_mac", true ],
      [ "darwin25", "i686", false ] => [ "intel_mac", true ],
      [ "darwin25", "x86_64", true ] => [ "apple_silicon", false ],
      [ "darwin25", "x86_64", nil ] => [ "intel_mac", false ],
      [ "darwin25", "", false ] => [ "intel_mac", false ],
      [ "darwin25", nil, nil ] => [ "intel_mac", false ],
      [ "darwin25", "arm64", nil ] => [ "apple_silicon", false ],
      [ "linux-gnu", "x86_64", false ] => [ "linux", false ]
    }.each do |(host_os, cpu, under), (kind, intel)|
      platform = Brain::Platform.detect(host_os:, cpu:, kernel: "", under: -> { under })
      assert_equal [ kind, intel ], [ platform.kind, platform.intel_mac? ], [ host_os, cpu, under ].inspect
    end
    assert_equal %w[ intel_mac ], Brain::Platform::KINDS.select { Brain::Platform.new(it).intel_mac? }
  end

  test "asks macOS only of an Intel Ruby, and reads its answers and its silence" do
    never = -> { flunk "asked with no need" }
    Brain::Platform.detect(host_os: "darwin25", cpu: "arm64", kernel: "", under: never)
    Brain::Platform.detect(host_os: "linux-gnu", cpu: "x86_64", kernel: "", under: never)

    Dir.mktmpdir do |dir|
      # What macOS knows by each name, and what else it knows: another name's 1 says nothing of the processor.
      { "sysctl.proc_translated) echo 1;; hw.optional.arm64) echo 1;;" => "apple_silicon", "sysctl.proc_translated) echo 0;; hw.optional.arm64) echo 1;;" => "apple_silicon",
        "sysctl.proc_translated) echo 1;;" => "apple_silicon", "sysctl.proc_translated) echo 0;; hw.optional.x86_64) echo 1;;" => "intel_mac",
        "hw.optional.x86_64) echo 1;; hw.optional.sse4_2) echo 1;;" => "intel_mac" }.each_with_index do |(answer, kind), index|
        program = File.join(dir, "sysctl-#{index}")
        File.write(program, <<~SH)
          #!/bin/sh
          [ "$1" = "-n" ] || { echo "names and values: 1"; exit 1; }
          shift
          for name in "$@"; do
            case "$name" in #{answer} *) echo "sysctl: unknown oid '$name'" >&2; failed=1;; esac
          done
          exit ${failed:-0}
        SH
        File.chmod(0o755, program)
        stub_const(Brain::Platform, :SYSCTL, program) do
          platform = Brain::Platform.detect(host_os: "darwin25", cpu: "x86_64", kernel: "")
          assert_equal [ kind, kind == "intel_mac" ], [ platform.kind, platform.intel_mac? ], answer
        end
      end
      stub_const(Brain::Platform, :SYSCTL, File.join(dir, "none")) do
        assert_not Brain::Platform.detect(host_os: "darwin25", cpu: "x86_64", kernel: "").intel_mac?, "nobody could be asked"
      end
    end
  end

  test "answers whether MLX runs here, on a Mac with Apple Silicon only" do
    assert Brain::Platform.new("apple_silicon").apple_silicon?
    %w[ intel_mac linux wsl2 ].each { assert_not Brain::Platform.new(it).apple_silicon?, it }
  end

  test "refuses a machine it does not know" do
    assert_raises(ArgumentError) { Brain::Platform.new("windows") }
  end

  test "runs a block as another machine, and comes back" do
    here = Brain::Platform.current.kind

    Brain::Platform.as("wsl2") { assert_equal "wsl2", Brain::Platform.current.kind }
    assert_raises(RuntimeError) { Brain::Platform.as("linux") { raise "falhou" } }

    assert_equal here, Brain::Platform.current.kind
  end
end
