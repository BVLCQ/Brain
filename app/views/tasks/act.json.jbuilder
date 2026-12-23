json.data { json.partial! "tasks/task", task: @task.reload }
json.summary @summary
warnings = [ *@task.list_warnings, *(t("tasks.warnings.win_refused", reason: @task.win_refused) if @task.win_refused) ]
json.warnings warnings if warnings.any?
