# The support bundle (spec/08 §9): one zip for troubleshooting, with no data and no secrets. It carries only what can be
# shown to hold neither:
#
# - the version, the system, Ruby, Rails, the environment and the official extensions that are on, by name: a declarative
#   or local extension is named by its owner, so neither it nor its check appears;
# - each check's level, the key of its cause and its fix, never the cause itself, which may name a file (`originals`);
# - the installer's last status lines (spec/08 §2): the step and the result of each, never its last error line, which
#   can carry a path or a value of the owner's;
# - Brain's log read down to what a line cannot hide data in: how many answers had each status, and the names of the
#   exceptions that are Brain's or its gems' own classes.
#
# Never a log line, a database, an original, the environment, a key or the credentials.
class Health::SupportBundle
  # The installer's status lines, by their keys (last-install.txt); anything else in the file stays out.
  INSTALL_FIELDS = /\A(?:result|step|version|system|arch|log|step\.\d+)=/
  # How much of the log's end is read.
  LOG_TAIL = 2.megabytes
  # A name that reads as an exception's; it is kept only when the app knows it as one.
  EXCEPTION = /\b(?:[A-Z][A-Za-z0-9]*::)*[A-Z][A-Za-z0-9]*(?:Error|Exception|Invalid|NotFound|Timeout|Refused|Required)\b/

  attr_reader :report, :machine, :now

  def initialize(report: Health::Report.current, machine: Health::Checks.machine, now: Time.current)
    @report, @machine, @now = report, machine, now
  end

  def filename
    "brain-suporte-#{now.utc.strftime("%Y%m%d-%H%M%S")}.zip"
  end

  def entries
    { "manifest.json" => JSON.pretty_generate(manifest), "last-install.txt" => install_status }.compact
  end

  def to_zip
    Zip.write(entries, at: now)
  end

  def manifest
    {
      brain: Brain::Constants::VERSION, system: machine.system_name, ruby: RUBY_VERSION, rails: Rails.version, environment: Rails.env,
      installed: machine.installed?, made_at: now.utc.iso8601, extensions: official_extensions.sort,
      checks: report.findings.select { official_check?(it) }.map { { check: it.check, level: it.level, reason: it.reason, checked_at: it.checked_at.utc.iso8601, fix: it.repair&.check } },
      log: log_summary
    }
  end

  # The installer's last status lines, for the bundle and for the setup's diagnosis (Setup::Diagnosis); nil when there is no file.
  def install_status
    if (file = machine.install_status_file)&.file?
      file.readlines(chomp: true).grep(INSTALL_FIELDS).map { it.gsub(Dir.home, "~") }.join("\n") + "\n"
    end
  rescue SystemCallError
    nil
  end

  private
    def official_extensions
      @official_extensions ||= Extension.on.where(kind: "official").pluck(:name)
    end

    # An extension's check is named "<extension>.<key>": only an official extension's is listed.
    def official_check?(finding)
      finding.reason != "extension" || official_extensions.include?(finding.check.split(".").first)
    end

    def log_summary
      lines = log_tail.lines
      { lines: lines.size, statuses: lines.filter_map { it[/\bCompleted (\d{3}) /, 1] }.tally.sort.to_h,
        exceptions: lines.flat_map { it.scan(EXCEPTION) }.select { exception_class?(it) }.tally.sort.to_h }
    end

    def log_tail
      file = machine.log_file
      return "" unless file.file?

      File.open(file, "rb") do |log|
        log.seek([ log.size - LOG_TAIL, 0 ].max)
        log.read.force_encoding(Encoding::UTF_8).scrub("")
      end
    rescue SystemCallError
      ""
    end

    def exception_class?(name)
      name.safe_constantize.then { it.is_a?(Class) && it <= Exception }
    rescue StandardError, LoadError
      false
    end

  # A zip of stored (uncompressed) entries, as PKWARE's APPNOTE lays it out: the standard library's Zlib gives the
  # CRC-32, so the bundle needs no gem.
  module Zip
    UTF8_NAMES = 0x0800
    VERSION = 20

    extend self

    def write(entries, at:)
      time, date = dos_time(at)
      output, directory = "".b, "".b

      entries.each do |name, content|
        name, content = name.b, content.to_s.b
        header = [ VERSION, UTF8_NAMES, 0, time, date, Zlib.crc32(content), content.bytesize, content.bytesize, name.bytesize, 0 ]
        directory << [ 0x02014b50, VERSION, *header, 0, 0, 0, 0, output.bytesize ].pack("VvvvvvvVVVvvvvvVV") << name
        output << [ 0x04034b50, *header ].pack("VvvvvvVVVvv") << name << content
      end

      output + directory + [ 0x06054b50, 0, 0, entries.size, entries.size, directory.bytesize, output.bytesize, 0 ].pack("VvvvvVVv")
    end

    private
      def dos_time(at)
        at = at.utc
        [ (at.hour << 11) | (at.min << 5) | (at.sec / 2), ((at.year - 1980) << 9) | (at.month << 5) | at.day ]
      end
  end
end
