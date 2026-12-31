# What P4-16b's pictures show, over the demo (bin/rails demo:reset): two switches he turned off, one he turned on
# of an extension that is gone, and three yeses that an agent brought and heard no to, each kept as the command layer keeps one. No agent runs.
Current.set(presence: "owner", via: "ui") { Preference.current.change_agent_limits({ "task_reopen" => false, "backup_now" => false }, name: "Reabrir uma tarefa") }
Preference.current.then { |kept| kept.update!(export_defaults: kept.export_defaults.merge("agent_limits" => kept.agent_limits.merge("fornadas_demo.create#99" => true))) }

task = Task.where(status: "fechada").order(:id).first
[ [ "task_reopen", "actions.reopen", "pode reabrir essa, faltou a nota", task.code ], [ "calendar_send", "focus.apply", "ok, põe na agenda", nil ],
  [ "plan_add", "plan.add_project", "pode criar o projeto da segunda fornada", Goal.order(:id).first.code ] ].each do |limit, command, words, code|
  Current.set(presence: "agent", actor_name: "claude-code", quote: words) { Preference.current.keep_refused_yes(limit: Autonomy::Limits.find(limit), command:, words:, code:) }
end
