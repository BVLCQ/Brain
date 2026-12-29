module OpportunityDrive
  # `opportunity_drive.bring_line_back` (Voltar a perguntar): the line he left as it is is asked about again.
  class BringLineBack
    def self.call(params)
      one_pager = Entry.find!(params["code"]).one_pager
      line = one_pager.left.find { it.row == params["line"] } || Entry.refuse(:opportunity_page_line_not_left)

      Brain::Extensions::OnePagers.bring_back!(Entry::DOOR, code: one_pager.code, line: line.row)
      { "code" => one_pager.code, "line" => line.row, "left" => false }
    end
  end
end
