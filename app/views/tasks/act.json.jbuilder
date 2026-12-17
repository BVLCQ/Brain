json.data { json.partial! "tasks/task", task: @task.reload }
json.summary @summary
json.warnings @task.list_warnings if @task.list_warnings.any?
