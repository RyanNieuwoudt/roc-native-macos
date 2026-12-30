import WorkerRuntime

## The macOS program: a runtime driver paired with its registered worker tasks.
## Both `Tea.program` and `Signals.program*` construct a `Program`.
Program := [].{

	## Runtime operations that the macOS host drives through `platform/main.roc`.
	Driver(state) : {
		version : U32,
		keys : () -> List(U8),
		init : List(U8) -> (state, List(U8), List(U8)),
		event : state, List(U8), List(U8), U32, U32, List(U8) -> (state, List(U8), List(U8)),
		handles : state, List(U8), List(U8), U32, U32, List(U8), List(Box(U64)) -> (state, List(U8), List(U8)),
		collect : state, U64, List(U8), List(Box(U64)) -> state,
		settle : state, List(U8), List(U8) -> (state, List(U8), List(U8)),
	}

	## A macOS program bound to a runtime driver and its worker catalogue.
	Program(state) : ProgramValue(state)

	## Construct a program directly from a runtime driver.
	from_driver : Driver(state) -> ProgramValue(state)
	from_driver = |d| ProgramValue.(
		{
			driver: d,
			with_worker_names: |_| d,
			workers: [],
		},
	)

	## Construct a program whose driver can rebind its worker-name check when
	## `with_workers` adds registrations.
	with_driver_builder : Driver(state), (List(Str) -> Driver(state)) -> ProgramValue(state)
	with_driver_builder = |d, rebuild| ProgramValue.(
		{
			driver: d,
			with_worker_names: rebuild,
			workers: [],
		},
	)

	## Check the default page with an empty boot sample. Calling this in a
	## top-level constant checks the mount at compile time, including the
	## platform's service declarations. The result is the command batch size.
	mounts : ProgramValue(state) -> U64
	mounts = |program_to_check| {
		(_, commands, _) = (Program.driver(program_to_check).init)([])
		commands.len()
	}

	## The runtime driver bound to this program.
	driver : ProgramValue(state) -> Driver(state)
	driver = |ProgramValue.({ driver: found, .. })| found

	## The worker catalogue a worker thread uses without mounting a window.
	workers : ProgramValue(state) -> List(WorkerRuntime.Registration)
	workers = |ProgramValue.({ workers: catalogue, .. })| catalogue
}

ProgramValue(state) :: {
	driver : Program.Driver(state),
	with_worker_names : List(Str) -> Program.Driver(state),
	workers : List(WorkerRuntime.Registration),
}.{

	## Register the worker tasks the program's requests may use.
	with_workers : ProgramValue(state), List(WorkerRuntime.Registration) -> ProgramValue(state)
	with_workers = |held, registrations| {
		combined = held.workers.concat(registrations)
		catalogue = match WorkerRuntime.catalogue(combined) {
			Ok(task_names) => task_names
			Err(err) => crash WorkerRuntime.format_catalogue_error(err)
		}
		{ ..held, driver: (held.with_worker_names)(catalogue), workers: combined }
	}
}
