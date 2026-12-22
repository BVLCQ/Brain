module Processes
  # The `processes.retire` command's class (P3-11a): Brain 2's `process retire`, the owner's act behind the reason gate
  # (ADR-0003 class 3). The gate asks the reason on the owner's page; the model refuses one without it, whoever calls.
  class Retire
    def self.call(params)
      process = Process.find_by_code!(params["code"])
      process.retire(reason: params["reason"])

      { "code" => process.code, "status" => process.status, "reason" => process.retired_reason }
    end
  end
end
