json.data { json.partial! "tasks/task", task: @task }
json.summary t("forms.actions.update.done", code: @task.code)
json.warnings @task.list_warnings if @task.list_warnings.any?
