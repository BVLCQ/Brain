module OpportunityDrive
  # `opportunity_drive.leave_line` (Deixar como está): a line of the Resumo that is his stays his, and Brain asks no more about it while its text in Brain, and why it is his, are the same.
  class LeaveLine
    # `digest` is of what he read: a page left open while the line changed is no word on what it is now.
    def self.call(params)
      one_pager = Entry.find!(params["code"]).one_pager
      line = one_pager.asked.find { it.row == params["line"] } || Entry.refuse(:opportunity_page_line_not_asked)
      Entry.refuse(:opportunity_page_line_changed) unless line.digest == params["digest"]

      Brain::Extensions::OnePagers.leave!(Entry::DOOR, page: one_pager.page, code: one_pager.code, line: line.row, label: line.label, question: line.digest)
      { "code" => one_pager.code, "line" => line.row, "left" => true }
    end
  end
end
