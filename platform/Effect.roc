import engine.Engine as Upstream
import engine.EngineHost

## Platform-owned service requests and commands shared by TEA and Signals.
Effect := [].{

	## One reference-counted handle minted by the platform host.
	HostHandle : EngineHost.HostHandle

	## Lifecycle and delivery policy for a service request.
	Policy : EngineHost.ServicePolicy

	## One framed message from a platform service: tag, bytes and owned handles.
	Frame : EngineHost.ServiceFrame

	## A non-final frame delivered while a service request stays live.
	Update : EngineHost.ServiceUpdate

	## One service answer, non-final update, or admission refusal.
	Outcome : EngineHost.ServiceOutcome

	## Encoded service request and admission/lifetime policy.
	RequestData : {
		kind : U16,
		payload : List(U8),
		handles : List(EngineHost.HostHandle),
		policy : EngineHost.ServicePolicy,
		local_refusal : [None, Refused(List(U8))],
	}

	## Encoded fire-and-forget service command operands and handles.
	CommandData : {
		kind : U16,
		payload : List(U8),
		handles : List(EngineHost.HostHandle),
	}

	## An unawaited operation produced by a typed platform command.
	ServiceCommand :: CommandData.{

		## Structural equality on command kind, payload and handle tokens.
		is_eq : _

		## Read the command's kind, payload and handles.
		data : ServiceCommand -> CommandData
		data = |ServiceCommand.(held)| held
	}

	## Where the host aligns a target within its scrolling ancestors.
	Align : Upstream.Align

	## One axis of an explicit scroll.
	Edge : Upstream.Edge

	## Whether a scroll uses native behavior, jumps or animates.
	ScrollBehavior : Upstream.ScrollBehavior

	## A request that is emitted and forgotten: a platform service command or a
	## UI focus/scroll command.
	Command : [
		ServiceCommand(ServiceCommand),
		ViewTransition(List(Str)),
		Focus(Str),
		Blur(Str),
		SelectText(Str),
		ApplyValue(Str),
		FocusInPlace(Str),
		ScrollIntoView(Str, { block : Align, inline : Align, behavior : ScrollBehavior }),
		ScrollTo(Str, { top : Edge, left : Edge, behavior : ScrollBehavior }),
	]

	## Construct a platform service command without awaiting a result.
	service_command : CommandData -> [ServiceCommand(ServiceCommand)]
	service_command = |data| ServiceCommand(ServiceCommand.(data))

	## Runtime-inspectable representation of an [Ask].
	AskData(output, error) : [
		Request({ data : RequestData, read : (EngineHost.ServiceOutcome -> Try(output, error)) }),
		Command(Command),
		Again(({} -> Try(output, error))),
	]

	## A typed platform request paired with its result decoder, usable from both
	## TEA (`Tea.send`, `Tea.sub`) and Signals (`Signals.watch`, `Signals.on_post`).
	Ask(output, error) :: AskData(output, error).{

		## Transform a successful answer without changing the request or its errors.
		map_ok : Ask(a, e), (a -> b) -> Ask(b, e)
		map_ok = |Ask.(inner), f| Ask.(
			match inner {
				Request({ data, read }) => Request({ data, read: |outcome| read(outcome).map_ok(f) })
				Command(cmd) => Command(cmd)
				Again(read) => Again(|u| read(u).map_ok(f))
			},
		)

		## Transform an error without changing the request or its answer type.
		map_err : Ask(o, a), (a -> b) -> Ask(o, b)
		map_err = |Ask.(inner), f| Ask.(
			match inner {
				Request({ data, read }) => Request({ data, read: |outcome| read(outcome).map_err(f) })
				Command(cmd) => Command(cmd)
				Again(read) => Again(|u| read(u).map_err(f))
			},
		)

		## Classify the whole typed result.
		map : Ask(a, e), (Try(a, e) -> Try(b, f)) -> Ask(b, f)
		map = |Ask.(inner), f| Ask.(
			match inner {
				Request({ data, read }) => Request({
					data,
					read: |outcome| {
						answer = read(outcome)
						holder = [answer]
						kept_until(holder, f(answer))
					},
				})
				Command(cmd) => Command(cmd)
				Again(read) => Again(
					|u| {
						answer = read(u)
						holder = [answer]
						kept_until(holder, f(answer))
					},
				)
			},
		)

		## The engine request as data, for pure request/answer tests.
		sent : Ask(o, e) -> Upstream.Request
		sent = |held| Effect.to_engine_ask(held).sent()
	}

	## Construct a typed platform service request.
	ask : RequestData, (EngineHost.ServiceOutcome -> Try(output, error)) -> Ask(output, error)
	ask = |data, read| Ask.(Request({ data, read }))

	## Issue a command, which has no result, alongside a plan's typed asks.
	command : Command -> Ask(output, error)
	command = |cmd| Ask.(Command(cmd))

	## Queue a follow-up in this turn, answered with an empty value.
	again : {} -> Ask({}, error)
	again = |_| Ask.(Again(|_| Ok({})))

	## Unwrap an [Ask] for a runtime dispatcher (such as TEA or the Signals adapter).
	unwrap_ask : Ask(output, error) -> AskData(output, error)
	unwrap_ask = |Ask.(inner)| inner

	## Lower a platform [Command] into roc-signals' `Engine.Command`.
	to_engine_command : Command -> Upstream.Command
	to_engine_command = |cmd| match cmd {
		ServiceCommand(ServiceCommand.(data)) => EngineHost.service_command(data)
		ViewTransition(names) => ViewTransition(names)
		Focus(name) => Focus(name)
		Blur(name) => Blur(name)
		SelectText(name) => SelectText(name)
		ApplyValue(name) => ApplyValue(name)
		FocusInPlace(name) => FocusInPlace(name)
		ScrollIntoView(name, props) => ScrollIntoView(name, props)
		ScrollTo(name, props) => ScrollTo(name, props)
	}

	## Lower a platform [Ask] into roc-signals' `Engine.Ask`.
	to_engine_ask : Ask(output, error) -> Upstream.Ask(output, error)
	to_engine_ask = |Ask.(inner)| match inner {
		Request({ data, read }) => EngineHost.service_ask(data, read)
		Command(cmd) => Upstream.command(Effect.to_engine_command(cmd))
		Again(read) => Upstream.again({}).map(|_| read({}))
	}
}

## Retain a freshly decoded answer across `f(answer)` so a callback that reads
## it twice does not hit the upstream Roc 0.1.0 RC bug (see Core.kept_until).
kept_until : List(a), b -> b
kept_until = |holder, made| if (holder.is_empty()) crash "internal: Effect.kept_until: empty holder" else made

## Effect.Ask supports map_ok, map_err, map and runtime unwrapping.
expect {
	policy : EngineHost.ServicePolicy
	policy = { dispose: Keep, supersede: Cancel, keep_current: Allow, delivery: OneShot, exclusive: 0 }
	raw = Effect.ask(
		{ kind: 99, payload: [1, 2], handles: [], policy, local_refusal: None },
		|outcome| match outcome {
			Answered({ tag: 100, payload: [n], handles: [] }) => Ok(n)
			Refused => Err(Refused)
			_ => Err(Bad)
		},
	)
	mapped = raw
		.map_ok(|n| n.to_u64() * 10)
		.map_err(
			|err| match err {
				Refused => "refused"
				Bad => "bad"
			},
		)
		.map(
			|res| match res {
				Ok(v) if v >= 50 => Ok(v)
				Ok(_) => Err("small")
				Err(msg) => Err(msg)
			},
		)
	match Effect.unwrap_ask(mapped) {
		Request({ data, read }) =>
			data.kind == 99
				and data.payload == [1, 2]
				and read(Answered({ tag: 100, payload: [7], handles: [] })) == Ok(70)
				and read(Answered({ tag: 100, payload: [2], handles: [] })) == Err("small")
				and read(Refused) == Err("refused")
		_ => Bool.False
	}
}

## Effect.Command preserves equality for service commands and focus commands.
expect {
	c1 : Effect.Command
	c1 = Effect.service_command({ kind: 231, payload: [], handles: [] })
	c2 : Effect.Command
	c2 = Effect.service_command({ kind: 231, payload: [], handles: [] })
	c3 : Effect.Command
	c3 = Focus("draft")
	c1 == c2 and c1 != c3
}
