## Check downloads, or a whole folder of them, against the digests that their publisher
## supplies. This is the page. Worker jobs own the results and digest the files: see
## src/Checks.roc for the jobs, and logic/Results.roc for the statements of their database.
app [grants, main] {
	logic: "../logic/main.roc",
	pf: platform "../../../platform/main.roc",
}

import logic.Bytes
import logic.Digest
import logic.Results
import logic.Signature
import logic.Sums
import logic.Verdict
import Checks
import Signatures
import pf.App
import pf.Clipboard
import pf.Files exposing [File, Received]
import pf.Format
import pf.Grants
import pf.Tea exposing [Cmd, Sub, View]
import pf.TeaUi as Ui
import pf.Worker
import pf.Workspace

# tag::signature-grant[]
## Workers digest the files, compare them and build the report. One runs the program of
## macOS that checks a signature, and the app can start no other. The app reads only the
## files and folders that a person drops or chooses. Without `Grants.files` it would stop
## as soon as it shows its file button. The results are in a database of its own.
grants = Grants.use([
	Grants.clipboard,
	Grants.files,
	Grants.sqlite,
	Grants.workers,
	Grants.cmd({ programs: ["/usr/sbin/spctl"] }),
])

# end::signature-grant[]

## The app registers all of its jobs below.
expect Grants.check(grants) == Ok({})

main : Tea.Program(Model, Msg)
main = Tea.program_boot(
	{},
	{ init, update, view, subscriptions },
).with_workers([
	Checks.check.registration(),
	Checks.compare.registration(),
	Checks.look.registration(),
	Checks.report.registration(),
	Checks.find.registration(),
	Signatures.check.registration(),
])

## What the files are compared with. A fresh edit replaces the list, and a fresh list
## replaces a paste.
Input : [Typed(Str), Reading(Str), Loaded(Str), Broken(Str)]

## The current round, which Clear raises, and what its jobs compare with. A round begins
## with nothing to compare with, so that needs no job. `list` counts up
## each time that this changes.
Now : { page : U64, round : U64, list : U64, expected : [Unasked, Ask(Checks.Expected)] }

beginning : Now
beginning = { page: 0, round: 0, list: 0, expected: Unasked }

nothing_in_sight : Checks.Page
nothing_in_sight = { totals: Verdict.nothing, list: { question: { round: 0, only_problems: Bool.False }, version: 0, total: 0, start: 0, rows: [] } }

## The rows that the list wants of a round. `change` goes up when a job has changed the
## results.
Wanted : { round : U64, only_problems : Bool, window : Ui.Window, change : U64 }

## One job looks at a time. Its answer starts the next if something else is wanted by then,
## so results that change quickly never stop a look before it can answer.
Sight : { wanted : Wanted, asked : Wanted, answered : Wanted }

first_look : Wanted
first_look = { round: 0, only_problems: Bool.False, window: { start: 0, count: 16 }, change: 0 }

go_on : Sight -> Sight
go_on = |sight| if (sight.asked == sight.answered and sight.wanted.change != 0) { ..sight, asked: sight.wanted } else sight

# tag::four-at-once[]
## What is still to check. Four jobs run at once, so that a small file seldom waits behind a
## large one, and the other jobs find a place. The number tells a part from an equal one.
Checking : { waiting : List(Checks.Source), next : U64, jobs : List(Job) }

Job : [Free, Taken({ number : U64, source : Checks.Source })]

nothing_to_check : Checking
nothing_to_check = { waiting: [], next: 1, jobs: List.repeat(Free, 4) }

## Give the free places to what has waited longest.
start : Checking -> Checking
start = |{ waiting, next, jobs }| jobs.fold(
	{ waiting, next, jobs: [] },
	|held, job| match (job, held.waiting) {
		(Free, [source, .. as others]) => { waiting: others, next: held.next + 1, jobs: held.jobs.append(Taken({ number: held.next, source })) }
		_ => { ..held, jobs: held.jobs.append(job) }
	},
)

# end::four-at-once[]

## A digest to copy, and the name of its file.
Copy : { name : Str, digest : Str }

## A file of the folder that the person wants to see, by its path there.
Lookup : { path : Str, in_app : [Finder, QuickLook] }

## The choices of files that wait for an answer, and every answer so far.
Signed : { waiting : U64, found : List(Signatures.Signed) }

no_signatures : Signed
no_signatures = { waiting: 0, found: [] }

Model : {
	region : Format.Region,
	now : Now,

	## The totals and the rows near those in sight, from one answer.
	page : Checks.Page,

	sight : Sight,
	input : Input,

	## The last `list` of `now` that every row was judged by. If its job fails, the rows
	## stay a mixture, and this number stays behind.
	judged : U64,

	checking : Checking,
	read : Bytes.So,
	folder : [NoFolder, In(Files.Folder)],
	refused : U64,
	panel_open : Bool,
	signatures : Signed,
	next_sign : U64,
	active_signs : List(U64),
	previewing : [NotPreviewing, Previewing(File)],
	preview_serial : U64,
	message : Str,
}

Msg : [
	AppEvent(Try(App.Event, [Refused])),
	PickFiles,
	PickedFiles(Try(Files.PickFilesResult, Files.PickFilesError)),
	PickFolder,
	PickedFolder(Try(Files.PickFolderResult, Files.PickFolderError)),
	Receive(Received),
	TypeDigest(Str),
	SetOnlyProblems(Bool),
	WindowChanged(Ui.Window),
	Clear,
	FocusExpected,
	SaveReport,
	ReportBuilt(U64, Try(File, Worker.Error([NotBuilt]))),
	ReportSaved(Try(Files.SaveResult, Files.SaveError)),
	AskSignatures(Received),
	SignaturesChecked(U64, U64, Try(List(Signatures.Signed), Worker.Error({}))),
	CopyDigest(Copy),
	CopiedDigest(Str, Try({}, Clipboard.CopyError)),
	OpenRow(Lookup),
	FoundRow(U64, Lookup, Try(File, Worker.Error(Files.OpenError))),
	ShownInFinder(Str, Try({ missing : U64 }, [NotGranted, NoFiles, TooManyFiles, FileGone, NotSaved, Refused])),
	QuickLookEnded(U64, Str, Try([Closed], Files.QuickLookError)),
	CheckProgress(U64, U64, Tea.ProgressInfo),
	Checked(U64, Results.Run, Job, Try(List(Str), Worker.Error(Checks.Failure))),
	Compared(U64, Try(Checks.ListProblem, Worker.Error(Checks.Failure))),
	Looked(Wanted, Try(Checks.Page, Worker.Error(Checks.Failure))),
]

init : App.Boot -> (Model, Cmd(Msg))
init = |boot| (
	{
		region: boot.region,
		now: { ..beginning, page: boot.seed.to_u64_wrap() },
		page: nothing_in_sight,
		sight: { wanted: first_look, asked: first_look, answered: first_look },
		input: Typed(""),
		judged: 0,
		checking: nothing_to_check,
		read: Bytes.nothing,
		folder: NoFolder,
		refused: 0,
		panel_open: Bool.False,
		signatures: no_signatures,
		next_sign: 1,
		active_signs: [],
		previewing: NotPreviewing,
		preview_serial: 0,
		message: "",
	},
	Tea.none(),
)

subscriptions : Model -> Sub(Msg)
subscriptions = |_| Tea.sub("app-events", App.events(), |event| AppEvent(event))

run_of : Now -> Results.Run
run_of = |{ page, round, .. }| { page, round }

check_key : U64 -> Str
check_key = |place| "check-${place.to_str()}"

sign_key : U64 -> Str
sign_key = |id| "sign-${id.to_str()}"

is_checking_now : Model -> Bool
is_checking_now = |model|
	model.checking.jobs.any(|job| job != Free)
		or (model.sight.wanted.change != 0 and (model.sight.wanted.round != model.sight.answered.round or model.sight.wanted.change != model.sight.answered.change))

status_of : Model -> Status
status_of = |model| {
	totals: model.page.totals,
	input: model.input,
	is_checking: is_checking_now(model),
	is_judged: model.now.expected == Unasked or model.now.list == model.judged,
}

want : Model, (Wanted -> Wanted) -> Model
want = |model, change| {
	sight = model.sight
	{ ..model, sight: go_on({ ..sight, wanted: change(sight.wanted) }) }
}

has_changed : Model -> Model
has_changed = |model| want(model, |wanted| { ..wanted, change: wanted.change + 1 })

check_also : Model, List(Checks.Source) -> Model
check_also = |model, sources| {
	held = model.checking
	{ ..model, checking: start({ ..held, waiting: held.waiting.concat(sources) }) }
}

ReconcileSnapshot : {
	round : U64,
	list : U64,
	expected : [Unasked, Ask(Checks.Expected)],
	asked : Wanted,
	jobs : List(Job),
	active_signs : List(U64),
}

update : Model, Msg -> (Model, Cmd(Msg))
update = |model, msg| {
	before = {
		round: model.now.round,
		list: model.now.list,
		expected: model.now.expected,
		asked: model.sight.asked,
		jobs: model.checking.jobs,
		active_signs: model.active_signs,
	}
	(next, extra) = step(model, msg)
	(next, Tea.batch(reconcile(before, next).concat(extra)))
}

step : Model, Msg -> (Model, List(Cmd(Msg)))
step = |model, msg| match msg {
	# tag::receive-files[]
	# Files that a person opens with the app come here too, also those that start it.
	AppEvent(Ok(FilesOpened(received))) => (receive(model, received), [])
	AppEvent(_) => (model, [])
	# end::receive-files[]
	# tag::pick-files[]
	# The answer comes whatever the window shows by then. After Cancel everything is as it was.
	PickFiles =>
		if model.panel_open {
			(model, [])
		} else {
			({ ..model, panel_open: Bool.True }, [Tea.send(Files.pick_files({ selection: MultipleFiles }), |answer| PickedFiles(answer))])
		}
	PickedFiles(answer) => {
		closed = { ..model, panel_open: Bool.False }
		match answer {
			Ok(PickedFiles(received)) => (receive(closed, received), [])
			Ok(Canceled) => (closed, [])
			Err(_) => ({ ..closed, message: "The panel could not open. Drop the files on the window instead." }, [])
		}
	}
	# end::pick-files[]
	# tag::pick-folder[]
	PickFolder =>
		if model.panel_open {
			(model, [])
		} else {
			({ ..model, panel_open: Bool.True }, [Tea.send(Files.pick_folder(), |answer| PickedFolder(answer))])
		}
	PickedFolder(answer) => {
		closed = { ..model, panel_open: Bool.False }
		match answer {
			Ok(PickedFolder(folder)) => (take_folder(closed, folder, { list: NoList, more: [], refused: 0 }), [])
			Ok(Canceled) => (closed, [])
			Err(_) => ({ ..closed, message: "The folder could not be opened. Choose it again." }, [])
		}
	}
	# end::pick-folder[]
	Receive(received) => (receive(model, received), [])
	TypeDigest(text) => (type_digest(model, text), [])
	SetOnlyProblems(is_on) => (want(model, |wanted| { ..wanted, only_problems: is_on }), [])
	WindowChanged(window) => (want(model, |wanted| { ..wanted, window }), [])
	Clear => {
		cleared = new_round(model, { expected: Ask(Nothing), folder: NoFolder, refused: 0 })
		({ ..cleared, input: Typed("") }, [])
	}
	FocusExpected => (model, [Tea.select_text("expected")])
	SaveReport => request_report(model)
	ReportBuilt(round, result) =>
		if round != model.now.round {
			(model, [])
		} else {
			match result {
				# tag::save-report[]
				Ok(file) => ({ ..model, message: "" }, [Tea.send(Files.save_file(file, { suggested_name: file.name() }), |answer| ReportSaved(answer))])
				# end::save-report[]
				Err(_) => ({ ..model, message: "Could not prepare the report. Free some space on the disk and try again." }, [])
			}
		}
	ReportSaved(answer) => (report_saved(model, answer), [])
	# Each choice of files has a job, and its answers come when it ends. Clear
	# changes `round`, which stops every job and the program that it runs.
	# tag::stop-signatures[]
	AskSignatures(received) => ask_signatures(model, received)
	SignaturesChecked(round, id, answer) =>
		if round != model.now.round {
			(model, [])
		} else {
			active_signs = model.active_signs.drop_if(|other| other == id)
			held = model.signatures
			match answer {
				Ok(found) => ({ ..model, active_signs, signatures: { waiting: held.waiting - 1, found: held.found.concat(found) } }, [])
				Err(_) => (
					{
						..model,
						active_signs,
						signatures: { ..held, waiting: held.waiting - 1 },
						message: "Could not check the signatures. Choose fewer files at once.",
					},
					[],
				)
			}
		}
	# end::stop-signatures[]
	# tag::copy-digest[]
	CopyDigest({ name, digest }) => (model, [Tea.send(Clipboard.copy_text(digest), |answer| CopiedDigest(name, answer))])
	CopiedDigest(name, answer) => match answer {
		Ok({}) => ({ ..model, message: "Copied the SHA-256 of ${name}." }, [])
		Err(_) => ({ ..model, message: "The SHA-256 of ${name} could not be copied. Try again." }, [])
	}
	# end::copy-digest[]
	# tag::show-in-finder[]
	# The page has no file for a row of a folder, so a job opens it once more.
	OpenRow(lookup) => match model.folder {
		In(folder) => (model, [Tea.latest("find", Checks.find.ask({ folder, path: lookup.path }), |answer| FoundRow(model.now.round, lookup, answer))])
		NoFolder => (model, [])
	}
	FoundRow(round, { path, in_app }, answer) =>
		if round != model.now.round {
			(model, [])
		} else {
			match (answer, in_app) {
				(Ok(file), Finder) => {
					name = file.name()
					(model, [Tea.send(Workspace.show_in_finder([file]), |shown| ShownInFinder(name, shown))])
				}
				# tag::quick-look[]
				# The request is open while the panel is. Another file takes the place of the first, and the panel stays.
				(Ok(file), QuickLook) => {
					serial = model.preview_serial + 1
					name = file.name()
					({ ..model, previewing: Previewing(file), preview_serial: serial }, [Tea.latest("quick-look", Files.quick_look(file), |ended| QuickLookEnded(serial, name, ended))])
				}
				# end::quick-look[]
				(Err(_), _) => ({ ..model, message: "${path} is no longer there, or can’t be opened." }, [])
			}
		}
	ShownInFinder(name, answer) => (if (answer.is_ok()) model else { ..model, message: "${name} could not be shown in Finder." }, [])
	QuickLookEnded(serial, name, answer) =>
		if serial != model.preview_serial {
			(model, [])
		} else {
			closed = { ..model, previewing: NotPreviewing }
			match answer {
				Err(_) => ({ ..closed, message: "${name} could not be shown in Quick Look." }, [])
				Ok(Closed) => (closed, [])
			}
		}
	# end::show-in-finder[]
	CheckProgress(place, number, { done, total }) =>
		match model.checking.jobs.get(place) {
			Ok(Taken({ number: active, .. })) if active == number => (has_changed({ ..model, read: Bytes.heard(model.read, place, { done, total }) }), [])
			_ => (model, [])
		}
	Checked(place, run, job, answer) =>
		if run.round != model.now.round or model.checking.jobs.get(place) != Ok(job) {
			(model, [])
		} else {
			(checked(model, place, job, answer), [])
		}
	Compared(list, answer) =>
		if list != model.now.list {
			(model, [])
		} else {
			(compared(model, list, answer), [])
		}
	# tag::look-for-rows[]
	Looked(asked, answer) => {
		next = want_answered(model, asked)
		applied = match answer {
			Ok(page) => if (asked.round == next.now.round) { ..next, page } else next
			Err(_) => { ..next, message: "The results could not be read, so the rows may be old. Press Clear and try again." }
		}
		(applied, [])
	}
	# end::look-for-rows[]
}

want_answered : Model, Wanted -> Model
want_answered = |model, asked| {
	sight = model.sight
	{ ..model, sight: go_on({ ..sight, answered: asked }) }
}

reconcile : ReconcileSnapshot, Model -> List(Cmd(Msg))
reconcile = |old, new| {
	var $cmds = []
	# tag::check-place[]
	# Four worker slots. Clear empties every place, which stops its job.
	run = run_of(new.now)
	for place in [0.U64, 1.U64, 2.U64, 3.U64] {
		old_job = old.jobs.get(place) ?? Free
		new_job = new.checking.jobs.get(place) ?? Free
		if old_job != new_job or (old.round != new.now.round and new_job != Free) {
			match new_job {
				Free => {
					$cmds = $cmds.append(Tea.cancel(check_key(place)))
				}
				Taken({ number, source }) => {
					$cmds = $cmds.append(
						Tea.latest_with_progress(
							check_key(place),
							Checks.check.ask({ run, source }),
							{
								every_ms: 100,
								on_progress: |info| CheckProgress(place, number, info),
								on_result: |answer| Checked(place, run, new_job, answer),
							},
						),
					)
				}
			}
		}
	}
	# end::check-place[]
	# A list can take long to read, so the job stops when another takes its place.
	if new.now.expected != old.expected or new.now.list != old.list or new.now.round != old.round {
		match new.now.expected {
			Unasked => {
				$cmds = $cmds.append(Tea.cancel("compare"))
			}
			Ask(expected) => {
				list = new.now.list
				$cmds = $cmds.append(Tea.latest("compare", Checks.compare.ask({ run, number: list, expected }), |answer| Compared(list, answer)))
			}
		}
	}
	# One look runs at a time; when it answers, `go_on` advances `asked` if more is wanted.
	if new.sight.asked != old.asked and new.sight.asked.change != 0 {
		asked = new.sight.asked
		$cmds = $cmds.append(
			Tea.send(
				Checks.look.ask({
					run: { page: new.now.page, round: asked.round },
					question: { round: asked.round, only_problems: asked.only_problems },
					window: asked.window,
				}),
				|answer| Looked(asked, answer),
			),
		)
	}
	# When a folder starts a new round, stop any in-flight report, find, quick-look and signature jobs.
	if new.now.round != old.round {
		$cmds = $cmds
			.append(Tea.cancel("report"))
			.append(Tea.cancel("find"))
			.append(Tea.cancel("quick-look"))
			.concat(old.active_signs.map(|id| Tea.cancel(sign_key(id))))
	}
	$cmds
}

## The native text field stays mounted while values and outcomes change.
view : Model -> View(Msg)
view = |model| {
	region = model.region
	totals = model.page.totals
	is_checking = is_checking_now(model)
	only_problems = model.sight.wanted.only_problems
	status = status_of(model)
	field_value = match model.input {
		Typed(text) => text
		_ => ""
	}
	signature_status = if (model.signatures.waiting > 0) "Checking signatures…" else Signature.summary(model.signatures.found.map(|one| one.answer))
	Ui.window(
		{
			title: AppTitle,
			frame: Remember("main"),
			min_size: Constrained({ width: Points(660), height: Points(480) }),
		},
		Ui.form(
			{
				on_submit: Handled(SaveReport),
				spacing: 12,
				align: Fill,
				padding: All(16),
				width: AtLeast(660),
			},
			[
				# tag::open-command[]
				Tea.memo(
					1,
					(if (model.panel_open) 1.U64 else 0) + (if (can_save(status)) 2 else 0),
					|| Ui.menu_bar(
						{
							file: [
								Ui.menu_action({
									title: "Open…",
									on_run: PickFiles,
									key: Key(Ui.command_key("o")),
									# A second press asks for no second panel.
									enabled: !model.panel_open,
								}),
								Ui.menu_action({
									title: "Open Folder…",
									on_run: PickFolder,
									key: Key(Ui.command_key("o").with_shift()),
									enabled: !model.panel_open,
								}),
								Ui.menu_separator(),
								Ui.menu_action({
									title: "Save Report…",
									on_run: SaveReport,
									key: Key(Ui.command_key("s")),
									enabled: can_save(status),
								}),
							],
							edit: [
								Ui.menu_action({
									title: "Focus Expected SHA-256",
									on_run: FocusExpected,
									key: Key(Ui.command_key("l")),
								}),
							],
						},
						[],
					),
				),
				# end::open-command[]
				Ui.hstack(
					{ align: Center, spacing: 10 },
					[
						Ui.image("checkmark.seal.fill", { style: Title1, color: Accent }),
						Ui.text("Checksum", { style: Title1, weight: Semibold }),
						Ui.spacer(),
						Ui.file_button("Check Signature…", { on_files: |received| AskSignatures(received), selection: MultipleFiles, icon: Symbol("signature") }),
						Ui.button("Choose Folder…", { on_press: PickFolder, icon: Symbol("folder.badge.plus") }),
						# Any file can have a digest, so this one has no `filters`.
						Ui.file_button("Choose Files…", { on_files: |received| Receive(received), selection: MultipleFiles, icon: Symbol("doc.badge.plus") }),
					],
				),
				Ui.drop_zone(
					{ on_drop: |received| Receive(received), folders: Take, padding: All(14), width: Fill },
					Ui.vstack(
						{ align: Center, spacing: 4 },
						[
							Ui.text("Drop downloads, a folder or a SHA256SUMS file here", { style: Headline }),
							Ui.text("Or paste the publisher’s SHA-256 below to check a single download.", { style: Caption1, color: SecondaryLabel }),
						],
					),
				),
				# Command-V takes files that were copied in Finder, also while Expected has the
				# focus. A copied digest still goes into the field.
				Ui.paste_files({ on_files: |received| Receive(received), folders: Take }),
				Ui.hstack(
					{ align: Center, spacing: 12 },
					[
						Ui.text("Expected", { weight: Medium }),
						Ui.text_field(
							field_value,
							{ label: "Expected SHA-256", placeholder: "Expected SHA-256", focus_name: Named("expected"), width: Fill, on_input: |text| TypeDigest(text) },
						),
					],
				),
				notice(note(model.input)),
				notice(refusal(model.refused, region)),
				notice(omission(totals.left_out, region)),
				Ui.checkbox("Only problems", { checked: only_problems, on_change: |is_on| SetOnlyProblems(is_on) }),
				if model.page.list.rows.is_empty() {
					Ui.box(
						{ width: Fill, height: Fill, fill: TextBackground, border: Line({ width: 1, color: Separator }) },
						# The scroll view gives way to a message below it, so the window keeps its size.
						Ui.scroll({ opening_height: 270, padding: All(14) }, Ui.text(no_rows(status, only_problems), { color: SecondaryLabel })),
					)
				} else {
					results(model, is_checking)
				},
				Ui.hstack(
					{ align: Center, spacing: 10 },
					[
						Ui.text(Verdict.summary(totals, is_checking, |count| Format.integer(count, region)), { weight: Semibold, digits: Monospaced }),
						how_far(model, is_checking),
						# VoiceOver reads this when it changes.
						Ui.status_text(signature_status, {}),
						Ui.spacer(),
						Ui.button("Clear", { on_press: Clear }),
						Ui.submit_button("Save Report…", { enabled: can_save(status), icon: Symbol("square.and.arrow.up") }),
					],
				),
				Signatures.answers(model.signatures.found),
				# VoiceOver reads this too when it changes.
				Ui.status_text(model.message, { text: { width: Fill, style: Caption1, overflow: Wrap } }),
			],
		),
	)
}

# tag::digest-bar[]
## One bar for all that is being checked. A short check ends with its first report, so it
## has only the spinner.
how_far : Model, Bool -> View(Msg)
how_far = |model, is_checking| {
	sizes = {
		waiting: model.checking.waiting.fold(Known(0), |sum, source| Bytes.plus(sum, size_of(source))),
		jobs: model.checking.jobs.map(
			|job| match job {
				Taken({ source, .. }) => size_of(source)
				Free => Known(0)
			},
		),
	}
	read = Bytes.all(model.read, sizes)
	if Bytes.is_under_way(read) {
		Ui.hstack(
			{ align: Center, spacing: 8 },
			[
				Ui.progress_bar(Bytes.bar(read), { label: "Computing digests", width: Fixed(120) }),
				Ui.text(Bytes.text(read, |count| Format.bytes(count, model.region)), { style: Caption1, color: SecondaryLabel, digits: Monospaced }),
			],
		)
	} else {
		Ui.progress_spinner(if (is_checking) Indeterminate else Idle, { label: "Computing digests", size: Small })
	}
}

# end::digest-bar[]

size_of : Checks.Source -> Bytes.Size
size_of = |source| match source {
	Dropped(files) => Known(files.fold(0, |sum, file| sum + file.size()))
	Chosen(_) => Unknown
}

## Say whether the report was saved, and what to do if it was not. The user
## who cancels knows that, so the app stays quiet.
# tag::report-saved[]
report_saved : Model, Try(Files.SaveResult, Files.SaveError) -> Model
report_saved = |model, answer| match answer {
	Ok(Saved(file)) => { ..model, message: "Saved ${file.name()}." }
	Ok(Canceled) => model
	Err(DiskFull) => { ..model, message: "The disk is full, so the report was not saved. Free some space and try again." }
	Err(AccessDenied) => { ..model, message: "Checksum may not write there, so the report was not saved. Choose another folder." }
	Err(_) => { ..model, message: "The report could not be written there. Try again or choose another folder." }
}

# end::report-saved[]

## Expose messages as readable text, without relying on a colour.
notice : Str -> View(Msg)
notice = |value| if (value.is_empty()) Ui.empty() else Ui.text(value, { width: Fill, style: Caption1, overflow: Wrap })

## The jobs have the rows, and the page only those near the ones in sight. So a folder of
## thousands mounts no more views than a drop of ten.
results : Model, Bool -> View(Msg)
results = |model, is_checking| {
	page = { ..model.page.list, rows: model.page.list.rows.map(|row| Verdict.seen(row, is_checking)) }
	Ui.paged_list(
		{
			label: "Results",
			filter: if (model.page.list.question.only_problems) "problems" else "",
			opening_height: 270,
			width: Fill,
			height: Fill,
		},
		{
			page,
			key: |row| "${if (row.verdict == Missing or row.verdict == Unseen) "lacking " else ""}${row.id.to_str()}",
			on_window: |window| WindowChanged(window),
		},
		|row| result_card(model.region, row),
	)
}

## Why the list has no rows.
no_rows : Status, Bool -> Str
no_rows = |{ totals, is_checking, is_judged, .. }, only_problems| {
	is_empty = Verdict.files(totals) + totals.missing + totals.unseen == 0
	if is_empty {
		if (is_checking) "Reading the files…" else "No files to show. Choose files or a folder to see their SHA-256 digests."
	} else if (only_problems and is_judged and !is_checking and totals.reading == 0) "No problems." else "No problems so far."
}

## Name and size identify the file. A symbol accompanies each verdict.
## The two lines of a mismatch mark the exact differing hex digits.
result_card : Format.Region, Verdict.Row -> View(Msg)
result_card = |region, item| Ui.vstack(
	{ align: Fill, spacing: 5, width: Fill },
	[
		Ui.hstack(
			{ align: Center, spacing: 8 },
			[
				Ui.image("doc", { color: SecondaryLabel }),
				Ui.text(item.name, { style: Headline, overflow: TruncateMiddle, width: Fill }),
				Ui.text(if (item.verdict == Missing or item.verdict == Unseen) "" else Format.bytes(item.size, region), { style: Caption1, color: SecondaryLabel }),
				Ui.text(Verdict.symbol(item.verdict), { weight: Bold }),
				Ui.text(Verdict.label(item.verdict), { weight: Medium }),
			],
		),
		Ui.hstack(
			{ align: Center, spacing: 8 },
			[
				Ui.text(Verdict.digest_lines(item), { design: Monospaced, style: Caption1, width: Fill, overflow: Wrap }),
				icon_button(
					"Copy this digest",
					"doc.on.doc",
					"Copy SHA-256 of ${item.name}",
					!item.digest.is_empty(),
					CopyDigest({ name: item.name, digest: item.digest }),
				),
				match item.verdict {
					# A link, or a file that can't be opened.
					Failed(_) => Ui.empty()
					_ if item.is_in_folder => row_menu(item.name)
					_ => Ui.empty()
				},
			],
		),
		Ui.divider(),
	],
)

## What else a person can do with a file of the folder.
row_menu : Str -> View(Msg)
row_menu = |path| Ui.menu_button(
	"Actions for ${path}",
	{
		items: [
			Ui.menu_action({ title: "Quick Look", on_run: OpenRow({ path, in_app: QuickLook }) }),
			Ui.menu_action({ title: "Show in Finder", on_run: OpenRow({ path, in_app: Finder }) }),
		],
		icon: Symbol("ellipsis.circle"),
		title_display: Hidden,
		bezel: Borderless,
		size: Small,
	},
)

## A small button in a row. VoiceOver reads its title, which names the file.
icon_button : Str, Str, Str, Bool, Msg -> View(Msg)
icon_button = |help, symbol, title, enabled, on_press| Ui.tooltip(
	help,
	Ui.button(title, { enabled, on_press, icon: Symbol(symbol), title_display: Hidden, bezel: Borderless, size: Small }),
)

## The lists among the files are for comparing, and the others for checking. A job can
## take 64 files. A folder in a drop is checked as one that was chosen, with the files
## and the list that came beside it.
receive : Model, Received -> Model
receive = |model, { files, folders, refused }| {
	lists = files.keep_if(|file| Sums.is_list(file.name()))
	var $rest = files.drop_if(|file| Sums.is_list(file.name()))
	var $parts = []
	while !$rest.is_empty() {
		$parts = $parts.append($rest.take_first(64))
		$rest = $rest.drop_first(64)
	}
	more = $parts.map(|part| Dropped(part))
	list = match lists {
		[] => NoList
		[file] => Compare(Reading(file.name()), Listed(file))
		_ => Compare(Broken("Choose one checksum list at a time."), Nothing)
	}
	match folders {
		[folder] => take_folder(model, folder, { list, more, refused })
		_ => {
			expected = match list {
				NoList => model
				Compare(input, digests) => compare_with(model, input, digests)
			}
			message = if (folders.is_empty()) "" else "Check one folder at a time."
			{ ..check_also(expected, more), refused, message }
		}
	}
}

## A folder begins a new round, as Clear does. What the person gave to compare with stays,
## and a list that was found in the folder before goes with it. `list` came with the folder
## and counts for more.
take_folder : Model, Files.Folder, { list : [NoList, Compare(Input, Checks.Expected)], more : List(Checks.Source), refused : U64 } -> Model
take_folder = |model, folder, { list, more, refused }| {
	started = new_round(model, { expected: Unasked, folder: In(folder), refused })
	(next_expected, next_input) = match (list, model.now.expected, model.input) {
		(Compare(new_input, digests), _, _) => (Ask(digests), new_input)
		(_, Ask(Listed(_)), _) | (_, Ask(Pasted(_)), _) => (model.now.expected, model.input)
		(_, _, Typed(_)) => (Unasked, model.input)
		_ => (Unasked, Typed(""))
	}
	now = started.now
	check_also({ ..started, now: { ..now, expected: next_expected }, input: next_input }, [Chosen(folder)].concat(more))
}

## Compare the files with something else. The job that does it judges every row again.
compare_with : Model, Input, Checks.Expected -> Model
compare_with = |model, input, expected| {
	now = model.now
	next_now = if (now.expected == Ask(expected) or (now.expected == Unasked and expected == Nothing)) now else { ..now, list: now.list + 1, expected: Ask(expected) }
	{ ..model, input, now: next_now }
}

type_digest : Model, Str -> Model
type_digest = |model, text| {
	updated = compare_with(
		model,
		Typed(text),
		match Digest.from_str(text) {
			Ok(digest) => Pasted(digest.to_str())
			Err(_) => Nothing
		},
	)
	{ ..updated, message: "" }
}

## The jobs of the round before stop, and what they still write is not in this one.
new_round : Model, { expected : [Unasked, Ask(Checks.Expected)], folder : [NoFolder, In(Files.Folder)], refused : U64 } -> Model
new_round = |model, { expected, folder, refused }| {
	now = model.now
	checking = model.checking
	want(
		{
			..model,
			now: { ..now, round: now.round + 1, list: now.list + 1, expected },
			page: nothing_in_sight,
			checking: { ..nothing_to_check, next: checking.next },
			read: Bytes.nothing,
			folder,
			previewing: NotPreviewing,
			preview_serial: model.preview_serial + 1,
			refused,
			message: "",
			signatures: no_signatures,
			active_signs: [],
		},
		|wanted| { ..first_look, round: wanted.round + 1, only_problems: wanted.only_problems, change: 0 },
	)
}

refusal : U64, Format.Region -> Str
refusal = |count, region| match count {
	0 => ""
	1 => "One item did not arrive or could not be opened. Add at most 4,096 files at once. Drop a folder here, or use Choose Folder."
	_ => "${Format.integer(count, region)} items did not arrive or could not be opened. Add at most 4,096 files at once. Drop a folder here, or use Choose Folder."
}

omission : U64, Format.Region -> Str
omission = |count, region| match count {
	0 => ""
	1 => "One item in the folder can’t be read, so it is not listed here."
	_ => "${Format.integer(count, region)} items in the folder can’t be read, so they are not listed here."
}

## A job has ended. Files that it left say so, because no job is there to check them.
## The next bar begins when nothing is left to check.
checked : Model, U64, Job, Try(List(Str), Worker.Error(Checks.Failure)) -> Model
checked = |model, place, job, answer| {
	held = model.checking
	next_read = match job {
		Taken({ source, .. }) if !held.waiting.is_empty() or held.jobs.any(|other| other != Free and other != job) => Bytes.leave(model.read, place, size_of(source))
		_ => Bytes.nothing
	}
	base = has_changed({
		..model,
		checking: start({ ..held, jobs: held.jobs.map(|other| if (other == job) Free else other) }),
		read: next_read,
	})
	match (job, answer) {
		(Taken({ source: Chosen(folder), .. }), Ok(lists)) => take_lists(base, folder, lists)
		(Taken({ source, .. }), Err(problem)) => { ..base, message: check_problem(source, problem) }
		_ => base
	}
}

## Compare a folder with the list at its top, unless the person gave something else to
## compare with, which counts for more, also a list that is of no use.
take_lists : Model, Files.Folder, List(Str) -> Model
take_lists = |model, folder, lists| match model.input {
	Typed("") => match lists {
		[] => compare_with(model, Broken("${folder.name()} has no checksum list at its top. Drop the list, or paste a digest."), Nothing)
		[name] => compare_with(model, Reading(name), InFolder(folder, name))
		_ => compare_with(model, Broken("This folder has ${lists.len().to_str()} checksum lists. Drop the one to compare with."), Nothing)
	}
	_ => model
}

check_problem : Checks.Source, Worker.Error(Checks.Failure) -> Str
check_problem = |source, problem| match (problem, source) {
	(Failed(NotKept(text)), _) => text
	(Failed(NotListed(NotPermitted)), Chosen(folder)) => "macOS doesn’t let Checksum read ${folder.name()}. Allow it under Files & Folders in System Settings, and choose the folder again."
	(Failed(NotListed(NotListable)), Chosen(folder)) => "The disk with ${folder.name()} can’t list its files here, so copy the folder to this Mac and choose the copy."
	(Failed(NotListed(_)), Chosen(folder)) => "${folder.name()} could not be read to its end, so this is not all of it. Press Clear and choose it again."
	_ => "The files could not be checked. Press Clear and try again."
}

## The list was read, or the digest taken, and every row judged again.
compared : Model, U64, Try(Checks.ListProblem, Worker.Error(Checks.Failure)) -> Model
compared = |model, list, answer| match answer {
	Ok(problem) => {
		base = has_changed({ ..model, judged: list })
		match (model.input, problem) {
			(Reading(name), Fine) => { ..base, input: Loaded(name) }
			(Reading(name), _) => { ..base, input: Broken(list_problem(name, problem)) }
			_ => base
		}
	}
	Err(Failed(NotKept(text))) => has_changed({ ..model, input: Broken(text) })
	Err(_) => has_changed({ ..model, input: Broken("The files could not be compared. Press Clear and try again.") })
}

list_problem : Str, Checks.ListProblem -> Str
list_problem = |name, problem| match problem {
	Invalid(InvalidUtf8) => "The checksum list is not UTF-8, so choose a text file."
	Invalid(EmptyList) => "The checksum list is empty, so choose a list containing SHA-256 digests."
	Invalid(MalformedLine({ line, reason })) => "Check line ${line.to_str()} of ${name} (${reason})."
	Unreadable | Fine => "The checksum list could not be read, so choose it again."
}

## What the window says about what it compares with.
note : Input -> Str
note = |input| match input {
	Typed(text) => match Digest.from_str(text) {
		_ if text.is_empty() => ""
		Ok(_) => ""
		Err(WrongLength({ actual, .. })) => "A SHA-256 digest needs 64 hex digits and this has ${actual.to_str()}."
		Err(InvalidHex({ char, .. })) => "Replace ‘${char}’ with a hex digit (0–9 or a–f)."
	}
	Reading(name) => "Reading ${name}…"
	Loaded(name) => "Comparing file names with ${name}."
	Broken(text) => text
}

Status : { totals : Verdict.Totals, input : Input, is_checking : Bool, is_judged : Bool }

## Return and the Save button share this guard. A check that isn't finished has no report.
can_save : Status -> Bool
can_save = |{ totals, input, is_checking, is_judged }| {
	is_reading = match input {
		Reading(_) => Bool.True
		_ => Bool.False
	}
	Verdict.files(totals) > 0 and totals.reading == 0 and totals.waiting == 0 and is_judged and !is_checking and !is_reading
}

request_report : Model -> (Model, List(Cmd(Msg)))
request_report = |model| if can_save(status_of(model)) {
	round = model.now.round
	(
		{ ..model, message: "Preparing Checksums.csv…" },
		[Tea.latest("report", Checks.report.ask(run_of(model.now)), |result| ReportBuilt(round, result))],
	)
} else {
	(model, [])
}

## A signature needs no digest to compare with, so these files get no row.
ask_signatures : Model, Received -> (Model, List(Cmd(Msg)))
ask_signatures = |model, { files, refused, .. }| {
	base = { ..model, refused, message: "" }
	if files.is_empty() {
		(base, [])
	} else {
		round = model.now.round
		id = model.next_sign
		held = model.signatures
		(
			{
				..base,
				next_sign: id + 1,
				active_signs: model.active_signs.append(id),
				signatures: { ..held, waiting: held.waiting + 1 },
			},
			[Tea.latest(sign_key(id), Signatures.check.ask(files), |answer| SignaturesChecked(round, id, answer))],
		)
	}
}

## A useful refusal message.
expect refusal(0, Format.en_us).is_empty() and refusal(2, Format.en_us).contains("2 items") and refusal(2, Format.en_us).contains("4,096 files")
