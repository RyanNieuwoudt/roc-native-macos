import pf.Files exposing [File]
import pf.Worker
import logic.Library

## Build the preset's JSON file in a worker and return its `File` handle.
## The page sends the name and text via `Tea.latest` in `main.roc`, then
## offers the finished file to the save panel (`Files.save_file`).
##
## For a task that reads a file, see `Words.read` and `Editor.load`.
## https://lukewilliamboswell.github.io/roc-native-macos/services.html#workers
Export := [].{

	## What a job is given: the preset's name and its file's text.
	Job : { name : Str, text : Str }

	## The task. Its name is namespaced and unversioned; two tasks with one
	## name are an error.
	# tag::export-task[]
	task : Worker.Task(Job, File, [TooLarge])
	task = Worker.task({ name: "app.example/export-preset", run!: Export.build! })
	# end::export-task[]

	## The job: a JSON file named for the preset, holding its text.
	build! : Job => Try(File, [TooLarge])
	build! = |{ name, text }| {
		out = Files.build!({ name: "${Library.slug(name)}.json", mime: Mime("application/json") })
		out.append!(text.to_utf8())?
		Ok(out.finish!())
	}
}
