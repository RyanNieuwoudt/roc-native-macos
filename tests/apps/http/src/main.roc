app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.App
import pf.Files
import pf.Format
import pf.Grants
import pf.Http
import pf.Tea
import pf.TeaUi as Ui
import pf.Worker

# tag::http-grants[]
## Allow the default URL, the closed port used by its failure spec, the recording
## server that serves the Release Explorer fixture on loopback, and a device with plain HTTP,
## whose host `macos.json` lists too.
## A request to any other origin fails before opening a connection. Add another
## exact origin to this list when the app needs another server.
grants = Grants.use([Grants.http({ origins: ["https://example.com", "http://127.0.0.1:9", "http://127.0.0.1:8737", "http://printer.invalid"] }), Grants.files, Grants.workers])
expect Grants.check(grants) == Ok({})
# end::http-grants[]

## Fetch a URL to see transfer progress, then the response status, size
## and a preview. `Tea.latest_with_progress` cancels the previous transfer when Fetch
## starts another request. Cancel stops the live request under the same key.
main : Tea.Program(Model, Msg)
# tag::http-env[]
main = Tea.program_boot({ env_vars: ["HTTP_FETCH_URL"] }, { init, update, view, subscriptions: |_| Tea.no_sub() }).with_workers([reader.registration()])

## A terminal or test can supply a starting URL. The HTTP grant still
## determines which origins the app may contact.
init : App.Boot -> (Model, Tea.Cmd(Msg))
init = |boot| (
	{
		url: App.boot_env(boot, "HTTP_FETCH_URL") ?? "https://example.com",
		timeout: Bool.False,
		request: { serial: 0, url: "", timeout: Bool.False, active: Bool.False },
		outcome: Idle,
		status: "Enter a URL and press Fetch.",
		preview: "",
	},
	Tea.none(),
)

# end::http-env[]

## The request's serial distinguishes successive fetches of the same URL.
Fetch : { serial : U64, url : Str, timeout : Bool, active : Bool }

## How the last request went, as the status badge shows it.
Outcome : [Idle, Fetching, Answered(U16), Failed(Str)]

Model : {
	url : Str,
	timeout : Bool,
	request : Fetch,
	outcome : Outcome,
	status : Str,
	preview : Str,
}

Msg : [
	UrlTyped(Str),
	ToggleTimeout(Bool),
	FetchPressed,
	CancelPressed,
	FileChosen(Files.Received),
	Receiving(U64, Tea.ProgressInfo),
	Answered(Fetch, Try(Http.Response, Http.HttpFailure)),
	BodyRead(Try(Str, Worker.Error([Unreadable, OutsideFile]))),
]

update : Model, Msg -> (Model, Tea.Cmd(Msg))
update = |model, msg| match msg {
	UrlTyped(typed) => ({ ..model, url: typed }, Tea.none())
	ToggleTimeout(on) => ({ ..model, timeout: on }, Tea.none())
	FetchPressed => start(model, Nothing)
	CancelPressed => (
		{
			..model,
			request: { ..model.request, active: Bool.False },
			outcome: Idle,
			status: "Cancelled #${model.request.serial.to_str()}",
		},
		Tea.cancel("fetch"),
	)
	FileChosen({ files, .. }) => match files {
		[file, ..] => start(model, Send(file))
		[] => (model, Tea.none())
	}
	Receiving(serial, transfer) => {
		of = match transfer.total {
			Known(total) => " of ${Format.bytes(total, Format.en_us)}"
			Unknown => ""
		}
		({ ..model, status: "Fetching #${serial.to_str()}: ${Format.bytes(transfer.done, Format.en_us)}${of}" }, Tea.none())
	}
	Answered(r, result) => answered(model, r, result)
	BodyRead(text) => ({ ..model, preview: text ?? "The body can't be read." }, Tea.none())
}

# tag::http-upload[]
## Start a GET request or upload a chosen file as the body.
start : Model, [Nothing, Send(Files.File)] -> (Model, Tea.Cmd(Msg))
start = |model, body| {
	next = { serial: model.request.serial + 1, url: model.url.trim(), timeout: model.timeout, active: Bool.True }
	timeout = if (next.timeout) Ms(2000) else Unlimited
	req = match body {
		Nothing => Http.http({ url: next.url, timeout, cache: NoStore })
		Send(file) => Http.upload(file, { url: next.url, method: "PUT", timeout })
	}
	(
		{
			..model,
			request: next,
			outcome: Fetching,
			status: "Fetching ${next.url} (#${next.serial.to_str()})…",
			preview: "",
		},
		Tea.batch([
			Tea.cancel("read"),
			# tag::http-watch[]
			Tea.latest_with_progress("fetch", req, { every_ms: 100, on_progress: |transfer| Receiving(next.serial, transfer), on_result: |result| Answered(next, result) }),
			# end::http-watch[]
		]),
	)
}

# end::http-upload[]

view : Model -> Tea.View(Msg)
view = |model| {
	request = model.request
	outcome = model.outcome
	Ui.vstack(
		{ spacing: 14, align: Fill, padding: All(6), width: AtLeast(520) },
		[
			Ui.text("HTTP fetch", { style: Title2, weight: Semibold }),
			Ui.box(
				{ fill: ControlBackground, radius: 12, padding: All(12), width: Fill },
				Ui.vstack(
					{ spacing: 8, align: Fill },
					[
						Ui.form(
							{ on_submit: Handled(FetchPressed), align: Fill },
							[
								Ui.hstack(
									{},
									[
										Ui.image("globe", { color: SecondaryLabel }),
										Ui.text_field(model.url, { label: "Request URL", placeholder: "https://…", on_input: |s| UrlTyped(s), bezel: Rounded, width: Fill }),
										Ui.submit_button("Fetch", { icon: Symbol("arrow.down.circle") }),
										Ui.button("Cancel", { on_press: CancelPressed, enabled: request.active }),
									],
								),
							],
						),
						Ui.hstack(
							{},
							[
								Ui.checkbox("Time out after 2 s", { checked: model.timeout, on_change: |on| ToggleTimeout(on) }),
								Ui.file_button("Send File…", { on_files: |r| FileChosen(r) }),
							],
						),
					],
				),
			),
			Ui.text("Response", { style: Headline }),
			Ui.hstack(
				{ spacing: 10 },
				[
					## The badge's colour follows the outcome.
					Ui.box(badge_look(outcome), Ui.text(badge_text(outcome), { style: Caption1, weight: Bold, color: Adaptive({ light: 0xffffff, dark: 0xffffff }) })),
					Ui.progress_spinner(if (request.active) Indeterminate else Idle, { label: "Request", size: Small }),
					Ui.text(model.status, { color: SecondaryLabel, overflow: TruncateMiddle, squeeze: Yield }),
				],
			),
			Ui.box(
				{ fill: TextBackground, border: Line({ color: Separator, width: 1 }), padding: All(14), radius: 12, width: Fill },
				Ui.text(
					if (model.preview.is_empty()) "The start of the body appears here." else model.preview,
					{ style: Callout, design: Monospaced, overflow: WrapUpTo(8), width: Fill, color: if (model.preview.is_empty()) TertiaryLabel else Label },
				),
			),
		],
	)
}

## A badge's words: the status code, or what happened instead.
badge_text : Outcome -> Str
badge_text = |outcome|
	match outcome {
		Idle => "IDLE"
		Fetching => "…"
		Answered(code) => code.to_str()
		Failed(why) => why
	}

## Green for 2xx, red for 4xx and 5xx, orange for a failure before any
## answer, grey otherwise.
badge_look : Outcome -> Ui.BoxProps
badge_look = |outcome| {
	fill : Ui.BoxFill
	fill = match outcome {
		Answered(code) if code >= 200 and code < 300 => Green
		Answered(code) if code >= 400 => Red
		Failed(_) => Orange
		_ => Gray
	}
	{ fill, radius: 5, padding: Axes({ horizontal: 7, vertical: 2 }) }
}

## The answer for the request it was issued for; a superseded or cancelled
## request never gets here.
answered : Model, Fetch, Try(Http.Response, Http.HttpFailure) -> (Model, Tea.Cmd(Msg))
answered = |model, r, result| {
	done = |outcome, text, cmd| (
		{ ..model, request: { ..r, active: Bool.False }, outcome, status: "#${r.serial.to_str()}: ${text}" },
		cmd,
	)
	match result {
		Ok(response) => done(
			Answered(response.status),
			"${Format.bytes(response.body.size(), Format.en_us)} from ${r.url}",
			Tea.latest("read", reader.ask(response.body), |res| BodyRead(res)),
		)
		Err(Timeout) => done(Failed("TIMEOUT"), "no answer within 2 s", Tea.none())
		Err(NotGranted) => done(Failed("NOT GRANTED"), "Grants.http does not list this server", Tea.none())
		Err(FileUnreadable) => done(Failed("NO FILE"), "the file has changed, so choose it again", Tea.none())
		Err(why) => done(Failed("FAILED"), Str.inspect(why), Tea.none())
	}
}

## A body can be long, so only a worker reads it, and only its start.
reader : Worker.Task(Files.File, Str, [Unreadable, OutsideFile])
reader = Worker.task({ name: "http/read", run!: |body| Ok(preview(body.read!({ start: 0, len: body.size().min(400) })?)) })

## Flatten the start of a response onto one line.
preview : List(U8) -> Str
preview = |start_of_body| Str.join_with(Str.from_utf8_lossy(start_of_body).split_on("\n").map(|line| line.trim()), " ")

## Trim and join the lines of a response preview.
expect preview("a\n  b".to_utf8()) == "a b"

## The badge distinguishes HTTP status from a transfer failure.
expect [badge_text(Answered(404)), badge_text(Failed("TIMEOUT"))] == ["404", "TIMEOUT"]
