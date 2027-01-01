## Browse the releases for one public repository. Change Repo.to_url to
## call another API and Release.decode to describe that API's response.
## The default build talks to GitHub. The recording build can only reach
## the local fixture server and never accepts an access token.
app [grants, main] {
	logic: "../logic/main.roc",
	pf: platform "../../../platform/main.roc",
	time: "https://github.com/lukewilliamboswell/roc-time/releases/download/0.6.1/roc-time-BXJSgpnY5WHHL3ww6LnqE4M8K3uYU8p9G5bvvn2pdQAb.tar.zst",
}

import logic.Outcome
import logic.Repo
import logic.Release
import pf.App
import pf.Files
import pf.Format
import pf.Grants
import pf.Http
import pf.Storage
import pf.Tea exposing [Cmd, View]
import pf.TeaUi as Ui
import pf.Worker
import pf.Workspace
import time.FixedOffset
import time.GregorianDate
import time.OffsetTimestamp
import "../config/selected/api-origin.txt" as origin : Str

## Select the API before compiling. Demo recordings use a loopback-only build.
api_origin = origin.trim()

github = "https://api.github.com"

uses_github : Str -> Bool
uses_github = |base| base == github

# tag::release-grants[]
## The address of a release comes from the server, so the browser gets only `https`.
## `sandbox` in `macos.json` lists `http` too, and `roc run macos test` compares the two.
grants = Grants.use([Grants.http({ origins: [api_origin] }), Grants.workers, Grants.open_urls({ schemes: ["https"] })])

# end::release-grants[]

## The app needs only the configured API origin and a decoder worker.
expect Grants.check(grants) == Ok({}) and (uses_github(api_origin) or api_origin == "http://127.0.0.1:8737")

## Each phase owns the active request under `job_key`.
## Each new submission changes the serial even for two identical loads.
Job : [
	Idle,
	Fetch({ serial : U64, project : Repo, token : Str }),
	Decode({ serial : U64, project : Repo, body : Files.File }),
	Reset({ serial : U64, headers : Outcome.Headers, signed_in : Bool }),
]

## Where the user is, which decides on what day a release came out and how to write it.
Place : { zone : App.Zone, region : Format.Region }

Model : {
	base : Str,
	place : Place,
	name : Str,
	token : Str,
	recent : List(Str),
	serial : U64,
	job : Job,
	progress : Ui.Progress,
	items : List(Release),
	selected : U64,
	message : Str,
	retry : Bool,
	untouched : Bool,
	unopened : Str,
}

Msg : [
	NameChanged(Str),
	TokenChanged(Str),
	Submit,
	SelectRelease(U64),
	OpenUrl(Str),
	UrlOpened(Try({}, [NotGranted, InvalidUrl, NotOpened, Refused])),
	Opened(Try({ project : Str, items : List(Release) }, Worker.Error([NoPage]))),
	DownloadProgress(U64, Tea.ProgressInfo),
	Fetched(U64, Try(Http.Response, Http.HttpFailure)),
	Decoded(U64, Try({ items : List(Release), page : Files.File }, Worker.Error([Unreadable, TooLarge, NotJson, NotReleases]))),
	ClockSampled(U64, Try(App.Boot, App.EnvironmentError)),
	Stored,
]

job_key : Str
job_key = "fetch"

latest_key : Str
latest_key = "latest"

main : Tea.Program(Model, Msg)
main = browser(api_origin)

browser : Str -> Tea.Program(Model, Msg)
browser = |base| Tea.program_boot(
	# A release can be older than the year of time-zone changes that an app gets by default.
	{ storage_keys: ["recent"], zone_days: 7305, env_vars: if (base == github) ["RELEASE_EXPLORER_GITHUB_TOKEN"] else [] },
	{
		init: |boot| init(base, boot),
		update,
		view,
		subscriptions: |_| Tea.no_sub(),
	},
).with_workers([decoder.registration(), opener.registration()])

## Only validated repository names go into storage. A token stays in
## memory for this run and is sent only to the GitHub API.
init : Str, App.Boot -> (Model, Cmd(Msg))
init = |base, boot| {
	stored_recent = App.boot_storage(boot, "recent")
	history = Repo.restore(stored_recent ?? "")
	token = App.boot_env(boot, "RELEASE_EXPLORER_GITHUB_TOKEN") ?? ""
	model : Model
	model = {
		base,
		place: { zone: boot.zone, region: boot.region },
		name: "roc-lang/roc",
		token,
		recent: history,
		serial: 0,
		job: Idle,
		progress: Indeterminate,
		items: [],
		selected: 0,
		message: "Enter an owner and repository, then press Return.",
		retry: Bool.False,
		untouched: Bool.True,
		unopened: "",
	}
	# The first launch has nothing to open.
	cmd = if (stored_recent.is_ok()) Tea.send(opener.ask({}), |answer| Opened(answer)) else Tea.none()
	(model, cmd)
}

# tag::release-watch[]
## Handle UI events, request replies, and cancellations. Starting a new load
## replaces `job_key`, cancelling any prior fetch, decode, or clock sample.
update : Model, Msg -> (Model, Cmd(Msg))
update = |model, msg| match msg {
	NameChanged(name) => ({ ..model, name, untouched: Bool.False }, Tea.none())
	TokenChanged(token) => ({ ..model, token, untouched: Bool.False }, Tea.none())
	Submit => submit(model)
	SelectRelease(id) => ({ ..model, selected: id, unopened: "" }, Tea.none())
	OpenUrl(page) => ({ ..model, unopened: "" }, Tea.send(Workspace.open_url(page), |answer| UrlOpened(answer)))
	UrlOpened(Ok({})) => (model, Tea.none())
	UrlOpened(Err(_)) => ({ ..model, unopened: "Not opened. Look for it on github.com." }, Tea.none())
	Opened(answer) => opened(model, answer)
	DownloadProgress(serial, sample) =>
		match model.job {
			Fetch({ serial: active, .. }) if active == serial =>
				({ ..model, progress: Outcome.download(sample.done, sample.total) }, Tea.none())
			_ => (model, Tea.none())
		}
	Fetched(serial, result) =>
		match model.job {
			Fetch({ serial: active, project, token }) if active == serial =>
				fetched(model, serial, project, token, result)
			_ => (model, Tea.none())
		}
	Decoded(serial, result) =>
		match model.job {
			Decode({ serial: active, project, .. }) if active == serial =>
				decoded(model, project, result)
			_ => (model, Tea.none())
		}
	ClockSampled(serial, answer) =>
		match model.job {
			Reset({ serial: active, headers, signed_in }) if active == serial => {
				now = match answer {
					Ok(fresh) if fresh.now_ms >= 0 => fresh.now_ms.to_u64_wrap() // 1000
					_ => 18446744073709551615
				}
				ended(model, Outcome.sentence({ status_or_error: Limit({ headers, signed_in }), now_epoch_s: now }), [])
			}
			_ => (model, Tea.none())
		}
	Stored => (model, Tea.none())
}

# end::release-watch[]

## Validate the untrimmed field. A typo clears any earlier result and
## cancels the job so an old response cannot cover the explanation.
submit : Model -> (Model, Cmd(Msg))
submit = |model| {
	cleared = { ..model, untouched: Bool.False, items: [], unopened: "", retry: Bool.False, progress: Indeterminate }
	match Repo.parse(model.name) {
		Err(_) => (
			{ ..cleared, job: Idle, message: "Enter a repository as owner/name, for example roc-lang/roc." },
			Tea.cancel(job_key),
		)
		Ok(project) => {
			serial = model.serial + 1
			token = model.token.trim()
			if !token.to_utf8().all(|b| b >= 33 and b <= 126) {
				return (
					{ ..cleared, job: Idle, message: "Remove spaces and line breaks from the token, or leave it blank." },
					Tea.cancel(job_key),
				)
			}
			(
				{
					..cleared,
					serial,
					job: Fetch({ serial, project, token }),
					message: "Loading ${project.to_str()}…",
				},
				Tea.latest_with_progress(
					job_key,
					request(model.base, project, token),
					{
						every_ms: 100,
						on_progress: |sample| DownloadProgress(serial, sample),
						on_result: |result| Fetched(serial, result),
					},
				),
			)
		}
	}
}

# tag::release-request[]
## Construct one GET from a validated repository. No user-entered URL
## can change the origin. The fixture variant serves one captured page.
request : Str, Repo, Str -> _
request = |base, project, token| {
	url = if (base == github) project.to_url() else "${base}/roc-releases.json"
	Http.http({ url, headers: request_headers(base, token), timeout: Ms(10000), cache: NoStore })
}

## Send the optional token only to the GitHub API.
request_headers : Str, Str -> Outcome.Headers
request_headers = |base, token| {
	accept = [("Accept", "application/vnd.github+json")]
	if (base == github and !token.is_empty()) accept.append(("Authorization", "Bearer ${token}")) else accept
}

# end::release-request[]

expect {
	accept = [("Accept", "application/vnd.github+json")]
	request_headers(github, "demo-only") == accept.append(("Authorization", "Bearer demo-only"))
		and request_headers(github, "") == accept
		and request_headers("http://127.0.0.1:8737", "demo-only") == accept
}

# tag::release-worker[]
## A response can be several megabytes, so its body is a file. Only this worker reads
## it, and it returns only the typed fields the window displays.
decoder : Worker.Task({ project : Str, body : Files.File }, { items : List(Release), page : Files.File }, [Unreadable, TooLarge, NotJson, NotReleases])
decoder = Worker.task({
	name: "release-explorer/decode",
	run!: |{ project, body }| {
		text = body.contents_utf8!({ max_bytes: body.size() }) ? |why| if (why == InvalidUtf8) NotJson else Unreadable
		items = Release.decode(text)?
		# One file holds the project and its page, so they always match.
		out = Files.build!({ name: "latest" })
		out.append!("${project}\n".to_utf8())?
		out.append_file!(body)
		Ok({ items, page: out.finish!() })
	},
})

# end::release-worker[]

## The page that loaded last, for the next launch. A launch without one, or
## with one that does not read, starts empty as the first launch did.
opener : Worker.Task({}, { project : Str, items : List(Release) }, [NoPage])
opener = Worker.task({
	name: "release-explorer/open-latest",
	run!: |{}| {
		file = Files.stored!(latest_key) ? |_| NoPage
		# A response has at most 16 MiB, and the project's name comes first.
		text = file.contents_utf8!({ max_bytes: 17_825_792 }) ? |_| NoPage
		{ before: project, after: body } = text.split_first("\n") ? |_| NoPage
		Ok({ project, items: Release.decode(body) ? |_| NoPage })
	},
})

## Show the stored page unless someone typed or pressed Load before it came.
opened : Model, Try({ project : Str, items : List(Release) }, Worker.Error([NoPage])) -> (Model, Cmd(Msg))
opened = |model, answer| match answer {
	Ok({ project, items: [first, .. as rest] }) if model.untouched => (
		{
			..model,
			name: project,
			items: [first].concat(rest),
			selected: first.id,
			message: "${project}  ·  ${count(rest.len() + 1, "release")} when last loaded",
		},
		Tea.none(),
	)
	_ => (model, Tea.none())
}

# tag::release-plan[]
## A rate-limit header has meaning only on a refused request. Every
## other non-success status can be explained without reading the body.
fetched : Model, U64, Repo, Str, Try(Http.Response, Http.HttpFailure) -> (Model, Cmd(Msg))
fetched = |model, serial, project, token, result| match result {
	Ok(response) =>
		if response.status >= 200 and response.status < 300 {
			(
				{ ..model, job: Decode({ serial, project, body: response.body }), message: "Reading the release notes…" },
				Tea.latest(job_key, decoder.ask({ project: project.to_str(), body: response.body }), |res| Decoded(serial, res)),
			)
		} else if Outcome.limited(response.status, response.headers) {
			(
				{ ..model, job: Reset({ serial, headers: response.headers, signed_in: !token.is_empty() }) },
				Tea.latest(job_key, App.environment({}), |res| ClockSampled(serial, res)),
			)
		} else {
			problem(model, Http({ status: response.status, project: project.to_str(), headers: response.headers }), [])
		}
	Err(failure) => problem(model, transport(failure), [])
}

decoded : Model, Repo, Try({ items : List(Release), page : Files.File }, Worker.Error([Unreadable, TooLarge, NotJson, NotReleases])) -> (Model, Cmd(Msg))
decoded = |model, project, result| match result {
	Ok({ items, page }) => {
		next_recent = Repo.remember(model.recent, project)
		save_recent = Tea.exec(Storage.local_set({ key: "recent", value: Str.join_with(next_recent, "\n") }))
		updated = { ..model, recent: next_recent }
		match items.first() {
			Err(_) => problem(updated, Empty, [save_recent])
			Ok(first) => (
				{
					..updated,
					items,
					selected: first.id,
					job: Idle,
					message: "${project.to_str()}  ·  ${count(items.len(), "release")}",
				},
				# The page is a convenience, so a full disk costs the next launch
				# its list and is not reported.
				Tea.batch([save_recent, Tea.send(Files.store(latest_key, page), |_| Stored)]),
			)
		}
	}
	Err(failure) => problem(model, decode_failure(failure), [])
}

transport : Http.HttpFailure -> Outcome.Result
transport = |failure| match failure {
	Timeout => Timeout
	Offline | NameNotFound | Unreachable | ConnectionLost => Network
	Tls(_) => Insecure
	Refused => Refused
	TooLarge => TooLarge
	DiskFull => DiskFull
	# The reader can do nothing about these but try again.
	NotGranted | InvalidUrl | RefusedHeader(_) | TooManyRedirects | TooManyHandles | FileUnreadable | Unavailable(_) => Failed
}

decode_failure : Worker.Error([Unreadable, TooLarge, NotJson, NotReleases]) -> Outcome.Result
decode_failure = |failure| match failure {
	Failed(NotJson) => NotJson
	Failed(NotReleases) => NotReleases
	_ => Interrupted
}

# end::release-plan[]

problem : Model, Outcome.Result, List(Cmd(Msg)) -> (Model, Cmd(Msg))
problem = |model, why, extra| ended(model, Outcome.sentence({ status_or_error: why, now_epoch_s: 0 }), extra)

ended : Model, Str, List(Cmd(Msg)) -> (Model, Cmd(Msg))
ended = |model, message, extra| (
	{ ..model, job: Idle, message, retry: Bool.True },
	Tea.batch(extra),
)

count : U64, Str -> Str
count = |n, noun| if (n == 1) "1 ${noun}" else "${n.to_str()} ${noun}s"

## The user sees a sentence for transport and worker failures alike.
expect transport(Timeout) == Timeout and transport(NameNotFound) == Network and transport(Tls(Expired)) == Insecure and transport(TooManyRedirects) == Failed and decode_failure(Failed(NotJson)) == NotJson and decode_failure(Refused) == Interrupted

# tag::view-on-github[]
## Open the page of a release in the person's browser. The browser comes forward, so
## only a failure needs a message.
view_on_github : Release -> View(Msg)
view_on_github = |release| Ui.button(
	"View on GitHub",
	{
		on_press: OpenUrl(release.page),
		enabled: !release.page.is_empty(),
		size: Small,
		icon: Symbol("arrow.up.right.square"),
	},
)

# end::view-on-github[]

## Submit starts or replaces a load. The combo box combines free input
## with a dropdown of the last twenty projects that returned a release list.
view : Model -> View(Msg)
view = |model| {
	picked = model.items.find_first(|item| item.id == model.selected)
	idle = model.job == Idle
	message_style = { style: Callout, color: SecondaryLabel, width: Fill, overflow: Wrap }
	spinner_progress = match model.job {
		Idle => Idle
		Fetch(_) => model.progress
		_ => Indeterminate
	}
	dock_progress = match model.job {
		Fetch(_) => model.progress
		_ => Idle
	}
	Ui.vstack(
		{ spacing: 12, padding: All(16), align: Fill, width: AtLeast(730) },
		[
			Ui.menu_bar(
				{
					file: [
						Ui.menu_action({
							title: "Open on GitHub",
							key: Key(Ui.command_key("o")),
							enabled: match picked {
								Ok(item) => !item.page.is_empty()
								Err(_) => Bool.False
							},
							on_run: match picked {
								Ok(item) => OpenUrl(item.page)
								Err(_) => OpenUrl("")
							},
						}),
					],
					view: [
						Ui.menu_action({
							title: "Reload",
							key: Key(Ui.command_key("r")),
							on_run: Submit,
						}),
					],
				},
				[],
			),
			Ui.hstack(
				{ align: Center, spacing: 8 },
				[
					Ui.image("shippingbox.fill", { style: Title1, color: Accent }),
					Ui.text("Release Explorer", { style: Title1, weight: Semibold }),
					Ui.spacer(),
					Ui.progress_spinner(spinner_progress, { label: "Loading releases", size: Small }),
					Ui.text("GitHub", { style: Headline, color: SecondaryLabel }),
				],
			),
			Ui.form(
				{ on_submit: Handled(Submit), align: Fill, spacing: 6 },
				[
					Ui.hstack(
						{ align: Center, spacing: 8 },
						[
							Ui.text("Repository", { weight: Medium }),
							Ui.combo_box(
								model.name,
								{
									label: "Repository",
									placeholder: "owner/name",
									width: Fill,
									suggestions: model.recent,
									on_input: |name| NameChanged(name),
								},
							),
							if (model.base == github)
								Ui.secure_field(
									model.token,
									{
										label: "GitHub token",
										placeholder: "Token (optional)",
										width: Fixed(160),
										on_input: |token| TokenChanged(token),
									},
								)
							else Ui.empty(),
							Ui.submit_button(if (model.retry) "Retry" else "Load", { icon: Symbol("arrow.clockwise") }),
						],
					),
					# Keep the polite status mounted so results speak without interrupting
					# the user or moving focus. Loading and decoding are visible only.
					Ui.status_text(if (idle) model.message else "", { text: message_style }),
					if (idle) Ui.empty() else Ui.text(model.message, message_style),
				],
			),
			Ui.split(
				{
					label: "Releases and details",
					opening_primary: 224,
					min_primary: 180,
					min_secondary: 320,
					remember: Remember("release-explorer"),
				},
				{
					primary: if model.items.is_empty() {
						Ui.box(
							{ radius: 10, fill: ControlBackground, width: Fill, height: Fill },
							Ui.scroll(
								{ opening_height: 370, padding: All(10) },
								Ui.text("Releases will appear here.", { color: SecondaryLabel, width: Fill, overflow: Wrap }),
							),
						)
					} else {
						Ui.list(
							{
								label: "Releases",
								style: SourceList,
								min_row_height: 42,
								opening_height: 370,
								width: Fill,
								height: Fill,
							},
							model.items.map(
								|item| {
									active = item.id == model.selected
									Tea.keyed(
										item.id.to_str(),
										Ui.row(
											{
												selected: if (active) Selected else Unselected,
												on_select: Handled(SelectRelease(item.id)),
												padding: Axes({ horizontal: 4, vertical: 4 }),
											},
											[
												Ui.vstack(
													{ align: Leading, spacing: 2, width: Fill },
													[
														Ui.text(item.name, { weight: Medium, overflow: TruncateTail, squeeze: Yield, width: Fill }),
														Ui.text(published(item.published_at, |ms| model.place.zone.offset_at(ms) ?? 0, model.place.region), { style: Caption1, color: SecondaryLabel }),
													],
												),
											],
										),
									)
								},
							),
						)
					},
					secondary: Ui.box(
						{ radius: 10, border: Line({ color: Separator, width: 1 }), fill: TextBackground, width: Fill, height: Fill },
						Ui.scroll(
							{ opening_height: 370, padding: All(16) },
							match picked {
								Err(_) => Ui.text("Choose a release to read its notes and see the available files.", { color: SecondaryLabel, overflow: Wrap, width: Fill })
								Ok(item) => details(model.place, model.unopened, item)
							},
						),
					),
				},
			),
			# tag::release-dock[]
			# Only the network transfer needs a Dock bar. Decoding, error
			# handling and cancellation all take the job out of Fetch.
			Ui.dock_tile({ progress: dock_progress }),
			# end::release-dock[]
		],
	)
}

details : Place, Str, Release -> View(Msg)
details = |place, unopened, item| {
	Ui.vstack(
		{ align: Fill, width: Fill, spacing: 10 },
		[
			Ui.text(item.name, { style: Title2, weight: Bold, overflow: Wrap, width: Fill }),
			Ui.hstack(
				{ align: Center, spacing: 10 },
				[
					Ui.box(badge(item.status), Ui.text(if (item.status == Prerelease) "Prerelease" else "Stable", { style: Caption1, weight: Bold })),
					Ui.text(published(item.published_at, |ms| place.zone.offset_at(ms) ?? 0, place.region), { color: SecondaryLabel }),
					Ui.text(item.tag_name, { design: Monospaced, style: Caption1, overflow: TruncateMiddle, squeeze: Yield }),
					Ui.spacer(),
					Ui.status_text(unopened, { text: { style: Caption1, color: SecondaryLabel } }),
					view_on_github(item),
				],
			),
			Ui.text("Release notes", { style: Headline }),
			Ui.text(if (item.body.trim().is_empty()) "No release notes." else item.body, { width: Fill, overflow: Wrap }),
			Ui.text("Files (${item.assets.len().to_str()})", { style: Headline }),
			if item.assets.is_empty() {
				Ui.text("No files attached.", { color: SecondaryLabel })
			} else {
				Ui.vstack(
					{ align: Fill, width: Fill, spacing: 8 },
					item.assets.map_with_index(
						|file, index| Tea.keyed(
							"${index.to_str()}/${file.name}",
							Ui.hstack(
								{ align: Center, spacing: 6, width: Fill },
								[
									Ui.image("doc.zipper", { color: SecondaryLabel }),
									Ui.text(file.name, { width: Fill, overflow: Wrap }),
									Ui.text(Format.bytes(file.size_bytes, place.region), { color: SecondaryLabel, digits: Monospaced, style: Caption1 }),
								],
							),
						),
					),
				)
			},
		],
	)
}

badge : Release.ReleaseStatus -> Ui.BoxProps
badge = |status| {
	fill : Ui.BoxFill
	fill = if (status == Prerelease) Adaptive({ light: 0xffe8bb, dark: 0x634204 }) else Adaptive({ light: 0xc9f3d9, dark: 0x145537 })
	{ fill, radius: 5, padding: Axes({ horizontal: 7, vertical: 3 }) }
}

## GitHub gives the time of a release in UTC. Show the day that it was for the user then,
## from the minutes that the user's clock was ahead.
published : Str, (I64 -> I32), Format.Region -> Str
published = |text, minutes_ahead, region| if (text.is_empty()) "Undated" else local_day(text, minutes_ahead).map_ok(|day| Format.date(day, region)) ?? text

local_day : Str, (I64 -> I32) -> Try(GregorianDate, _)
local_day = |text, minutes_ahead| {
	boundary = OffsetTimestamp.parse(text)?.boundary()?
	offset = FixedOffset.from_seconds(minutes_ahead(boundary.to_microseconds() // 1_000) * 60)
	{ before: day, .. } = offset.project({ boundary, calendar: Gregorian })?.to_gregorian_text()?.split_first("T")?
	GregorianDate.parse(day)
}

## A draft has no date, and a text that is no date stays as it is.
expect {
	ahead = |hours| |_| hours * 60
	late = "2026-01-02T20:00:00Z"
	published(late, ahead(0), Format.en_us) == "Jan 2, 2026" and published(late, ahead(11), Format.en_us) == "Jan 3, 2026" and published("2026-01-02T03:00:00Z", ahead(-5), Format.en_us) == "Jan 1, 2026"
		and published("", ahead(0), Format.en_us) == "Undated" and published("soon", ahead(0), Format.en_us) == "soon"
}
