import engine.Engine
import engine.EngineHost
import Boot
import Effect
import Environment
import FileInternal
import GivenInternal
import Layout
import ListWords
import Look
import Program
import ServiceWire
import StreamRemap
import WorkerRuntime

## Pure-Roc Elm-Architecture (TEA) runtime and Protocol 28 VDOM differ.
## Produces the exact wire command stream consumed by the unmodified Swift host (`libhost.a`).
TeaRuntime := [].{

	protocol_version : U32
	protocol_version = 28

	## Service command kind intercepted by `StreamRemap` for Signals-to-TEA island messages.
	island_emit_kind : U16
	island_emit_kind = 65000

	## One DOM/AppKit element attribute.
	Attr : { name : Str, value : Str }

	## One Protocol 28 dynamic property (`PROP` opcode 21).
	Prop : { id : U8, value : Str }

	## Transfer progress delivered on non-final tag-26 frames.
	ProgressInfo : { done : U64, total : [Known(U64), Unknown] }

	## Typed event handler attached to a TEA element listener.
	Handler(msg) : [
		Tap(msg),
		Click(Look.Click -> msg),
		Text(Str -> msg),
		Bool(Bool -> msg),
		Key(Look.Key -> msg),
		Size(Layout.Size -> msg),
		Files(GivenInternal.Received -> msg),
		DragOut({ place : FileInternal.DropPlace, lift : U64 } -> msg),
		Pointer(Look.Pointer -> msg),
		Gesture(Look.AskedGesture -> msg),
		PageGesture({ asked : Look.AskedGesture, row : [Row(U64), NoRow] } -> msg),
	]

	## One event listener declaration on an element node.
	Listener(msg) : {
		event : Str,
		kind : U8,
		policies : U32,
		handler : Handler(msg),
	}

	## Optional focus/scroll reference name tracked in `focus_map` for `REF` commands.
	FocusName : [Unnamed, Named(Str)]

	## One step of a mounted Signals-inside-TEA island.
	IslandStep : {
		next : IslandRunner,
		bytes : List(U8),
		emitted : List(List(U8)),
	}

	## Type-erased runner for a live embedded `roc-signals` island.
	IslandRunner :: {
		push_props : List(U8) -> IslandStep,
		event : U32, U32, List(U8) -> IslandStep,
		handles : U32, U32, List(U8), List(Box(U64)) -> IslandStep,
		answer : U64, List(U8), List(Box(U64)) -> IslandStep,
	}

	## Mount function for an embedded Signals-inside-TEA island.
	IslandMount : StreamRemap.Offsets, List(U8) -> IslandStep

	## Element properties passed to [elem].
	ElemProps(msg) : {
		tag : Str,
		key : [NoKey, Key(Str)],
		attrs : List(Attr),
		props : List(Prop),
		listeners : List(Listener(msg)),
		focus_name : FocusName,
		children : List(VNode(msg)),
	}

	## Declarative virtual node tree produced by a TEA `view`.
	VNode(msg) :: [
		Elem(ElemProps(msg)),
		Text(Str),
		Empty,
		Fragment(List(VNode(msg))),
		Lazy(Str, (() -> VNode(msg))),
		Island({ key : Str, props : List(U8), mount : IslandMount, on_emit : List(U8) -> msg }),
	]

	## Side-effect command returned from `init` or `update`.
	Cmd(msg) :: [
		None,
		Batch(List(Cmd(msg))),
		Send(SendReq(msg)),
		Cancel(Str),
		Exec(Effect.Command),
	]

	## Ongoing subscription declared by `subscriptions`.
	Sub(msg) :: [
		NoSub,
		Subs(List(Sub(msg))),
		Listen(SubReq(msg)),
		GuardLeave(Bool),
	]

	## Opaque-friendly runtime state owned by the host between turns.
	State(model, msg) : {
		model : model,
		mounted : Mounted,
		next_node_id : U32,
		next_handler_id : U32,
		next_req_id : U64,
		next_island_slot : U32,
		handlers : Dict(U64, Handler(msg)),
		focus_map : Dict(Str, U32),
		islands : Dict(U32, LiveIsland(msg)),
		pending_island_bytes : List(U8),
		active_subs : List(ActiveSub(msg)),
		pending_fx : List(PendingFx(msg)),
		queued_cmds : List(Cmd(msg)),
		guard_on : Bool,
		dirty : Bool,
		counters : Counters,
	}

	## Internal specification passed to [runner].
	ProgramSpec(model, msg) : {
		props : Boot.ProgramProps,
		init : Boot.Facts -> (model, Cmd(msg)),
		update : model, msg -> (model, Cmd(msg)),
		view : model -> VNode(msg),
		subscriptions : model -> Sub(msg),
	}

	## Build an element virtual node.
	elem : ElemProps(msg) -> VNode(msg)
	elem = |props| VNode.Elem(props)

	## Build a text virtual node.
	text : Str -> VNode(msg)
	text = |content| VNode.Text(content)

	## Build an empty placeholder node (Protocol 28 `COMMENT` node).
	empty : () -> VNode(msg)
	empty = || VNode.Empty

	## Splice zero or more sibling nodes directly into their parent element without a wrapper view.
	fragment : List(VNode(msg)) -> VNode(msg)
	fragment = |items| VNode.Fragment(items)

	## Attach a stable sibling diff key to an element or island node without adding a wrapper view.
	keyed : Str, VNode(msg) -> VNode(msg)
	keyed = |key, vnode| match vnode {
		VNode.Elem(props) => VNode.Elem({ ..props, key: Key(key) })
		VNode.Island(cfg) => VNode.Island({ ..cfg, key })
		other => other
	}

	## Build a memoized subtree keyed by `key`. When the previous mounted node at
	## the same slot is `Lazy` with an equal key, the thunk is skipped and 0 bytes are emitted.
	lazy : Str, (() -> VNode(msg)) -> VNode(msg)
	lazy = |key, thunk| VNode.Lazy(key, thunk)

	## Embed a live Signals-inside-TEA island mounted inside a container node.
	island : { key : Str, props : List(U8), mount : IslandMount, on_emit : List(U8) -> msg } -> VNode(msg)
	island = |cfg| VNode.Island(cfg)

	## Build an ingress-enabled [IslandMount] from a Signals `Store`, `Elem` view,
	## and props ingress decoder/handler without exposing `engine.EngineHost` to apps.
	island_store : {
		start : () -> Engine.Store(Engine.Stored(tag, st), h),
		view : () -> Engine.Elem(Engine.StoreRoot(Engine.Stored(tag, st))),
		decode_props : List(U8), List(EngineHost.HostHandle) -> Try(p, Str),
		on_props : Engine.HandlerOf(Engine.StoreRoot(Engine.Stored(tag, st)), p),
	} -> IslandMount
	island_store = |{ start, view, decode_props, on_props }| {
		raw = EngineHost.program_raw_store({}, |_| { start: start(), view: view() })
		prog = EngineHost.with_root_ingress(raw, { expect_initial: Bool.False, decode: |_, bytes, handles| decode_props(bytes, handles), handler: on_props })
		TeaRuntime.island_from_engine(prog)
	}

	## Wrap an `Engine.Program` (with or without `EngineHost.with_root_ingress`) as an [IslandMount].
	island_from_engine : Engine.Program(st) -> IslandMount
	island_from_engine = |prog| {
		driver = EngineHost.driver(prog)
		|offsets, initial_props| {
			(s0, raw0, _) = (driver.init)([])
			r0 = unwrap_remap(StreamRemap.remap(StreamRemap.init(), offsets, raw0))
			if initial_props.is_empty() {
				{
					next: wrap_engine_island(driver, s0, offsets, r0.state),
					bytes: r0.bytes,
					emitted: r0.emitted,
				}
			} else {
				(s1, raw1, _) = (driver.ingress)(s0, [], [], 1, initial_props, [])
				r1 = unwrap_remap(StreamRemap.remap(r0.state, offsets, raw1))
				{
					next: wrap_engine_island(driver, s1, offsets, r1.state),
					bytes: merge_batches(r0.bytes, r1.bytes),
					emitted: r0.emitted.concat(r1.emitted),
				}
			}
		}
	}

	## Wrap a standard `Program.Program` (such as `Signals.program_store`) as an [IslandMount].
	## Standard `Program.Driver` values do not carry an ingress entry point, so prop pushes are no-ops.
	island_from_program : Program.Program(st) -> IslandMount
	island_from_program = |prog| {
		driver = Program.driver(prog)
		|offsets, _initial_props| {
			(s0, raw0, _) = (driver.init)([])
			r0 = unwrap_remap(StreamRemap.remap(StreamRemap.init(), offsets, raw0))
			{
				next: wrap_host_island(driver, s0, offsets, r0.state),
				bytes: r0.bytes,
				emitted: r0.emitted,
			}
		}
	}

	## Transform the message type carried by a virtual node tree.
	map_view : VNode(a), (a -> b) -> VNode(b)
	map_view = |vnode, f| match vnode {
		VNode.Text(s) => VNode.Text(s)
		VNode.Empty => VNode.Empty
		VNode.Fragment(items) => VNode.Fragment(items.map(|child| map_view(child, f)))
		VNode.Lazy(key, thunk) => VNode.Lazy(key, || map_view(thunk(), f))
		VNode.Island({ key, props, mount, on_emit }) => VNode.Island({ key, props, mount, on_emit: |bytes| f(on_emit(bytes)) })
		VNode.Elem({ tag, key, attrs, props, listeners, focus_name, children }) =>
			VNode.Elem({
				tag,
				key,
				attrs,
				props,
				listeners: listeners.map(|l| { event: l.event, kind: l.kind, policies: l.policies, handler: map_handler(l.handler, f) }),
				focus_name,
				children: children.map(|child| map_view(child, f)),
			})
	}

	## No-op command.
	none : () -> Cmd(msg)
	none = || Cmd.None

	## Batch multiple commands in order.
	batch : List(Cmd(msg)) -> Cmd(msg)
	batch = |cmds| match cmds {
		[] => Cmd.None
		[single] => single
		_ => Cmd.Batch(cmds)
	}

	## Send a typed platform request and map its result to a message.
	send : Effect.Ask(a, e), (Try(a, e) -> msg) -> Cmd(msg)
	send = |ask, to_msg| make_send_cmd(NoKey, ask, 0, NoProgress, to_msg)

	## Send a typed platform request with non-final transfer progress callbacks.
	send_with_progress : Effect.Ask(a, e), { every_ms : U32, on_progress : ProgressInfo -> msg, on_result : Try(a, e) -> msg } -> Cmd(msg)
	send_with_progress = |ask, cfg| make_send_cmd(NoKey, ask, clamp_progress_ms(cfg.every_ms), OnProgress(cfg.on_progress), cfg.on_result)

	## Send a keyed request, cancelling any previous in-flight request with the same key.
	latest : Str, Effect.Ask(a, e), (Try(a, e) -> msg) -> Cmd(msg)
	latest = |key, ask, to_msg| make_send_cmd(Key(key), ask, 0, NoProgress, to_msg)

	## Send a keyed request with non-final transfer progress callbacks, cancelling any prior request with the same key.
	latest_with_progress : Str, Effect.Ask(a, e), { every_ms : U32, on_progress : ProgressInfo -> msg, on_result : Try(a, e) -> msg } -> Cmd(msg)
	latest_with_progress = |key, ask, cfg| make_send_cmd(Key(key), ask, clamp_progress_ms(cfg.every_ms), OnProgress(cfg.on_progress), cfg.on_result)

	## Cancel any live request started with [latest] / [latest_with_progress] under `key`.
	cancel : Str -> Cmd(msg)
	cancel = |key| Cmd.Cancel(key)

	## Execute a fire-and-forget platform or focus/scroll command.
	exec : Effect.Command -> Cmd(msg)
	exec = |cmd| Cmd.Exec(cmd)

	## Transform the message type carried by a command.
	map_cmd : Cmd(a), (a -> b) -> Cmd(b)
	map_cmd = |cmd, f| match cmd {
		Cmd.None => Cmd.None
		Cmd.Batch(items) => Cmd.Batch(items.map(|c| map_cmd(c, f)))
		Cmd.Cancel(key) => Cmd.Cancel(key)
		Cmd.Exec(c) => Cmd.Exec(c)
		Cmd.Send(req) => Cmd.Send({
			key: req.key,
			kind: req.kind,
			data: req.data,
			progress_ms: req.progress_ms,
			on_progress: match req.on_progress {
				NoProgress => NoProgress
				OnProgress(g) => OnProgress(|info| f(g(info)))
			},
			on_result: |outcome| (req.on_result)(outcome).map_ok(f),
			local_again: match req.local_again {
				NoAgain => NoAgain
				RunAgain(run) => RunAgain(|| run().map_ok(f))
			},
		})
	}

	## Empty subscription set.
	no_sub : () -> Sub(msg)
	no_sub = || Sub.NoSub

	## Combine multiple subscriptions.
	subs : List(Sub(msg)) -> Sub(msg)
	subs = |items| match items {
		[] => Sub.NoSub
		[single] => single
		_ => Sub.Subs(items)
	}

	## Subscribe to a keyed platform request stream (`Clock.interval`, `App.events`, `App.media_changes`, etc.).
	listen : Str, Effect.Ask(a, e), (Try(a, e) -> msg) -> Sub(msg)
	listen = |key, ask, to_msg| match Effect.unwrap_ask(ask) {
		Request({ data, read }) =>
			Sub.Listen({
				key,
				data,
				on_result: |outcome| Ok(to_msg(read(outcome))),
				local_again: NoAgain,
			})
		Command(_) => crash "contract: Tea subscription requires a request Ask, not a Command"
		Again(run) =>
			Sub.Listen({
				key,
				data: {
					kind: 0,
					payload: [],
					handles: [],
					policy: { dispose: Cancel, supersede: Cancel, keep_current: Allow, delivery: Subscription, exclusive: 0 },
					local_refusal: None,
				},
				on_result: |_| Err(Ignore),
				local_again: RunAgain(|| Ok(to_msg(run({})))),
			})
	}

	## Guard against leaving the app/window while `True`.
	guard_leave : Bool -> Sub(msg)
	guard_leave = |on| Sub.GuardLeave(on)

	## Transform the message type carried by a subscription.
	map_sub : Sub(a), (a -> b) -> Sub(b)
	map_sub = |sub, f| match sub {
		Sub.NoSub => Sub.NoSub
		Sub.GuardLeave(on) => Sub.GuardLeave(on)
		Sub.Subs(items) => Sub.Subs(items.map(|s| map_sub(s, f)))
		Sub.Listen(req) => Sub.Listen({
			key: req.key,
			data: req.data,
			on_result: |outcome| (req.on_result)(outcome).map_ok(f),
			local_again: match req.local_again {
				NoAgain => NoAgain
				RunAgain(run) => RunAgain(|| run().map_ok(f))
			},
		})
	}

	## Construct a host-ready `Program.Program` from a TEA specification.
	program : ProgramSpec(model, msg) -> Program.Program(State(model, msg))
	program = |spec| {
		checked = validate_props(spec.props)
		Program.with_driver_builder(
			build_driver(spec, checked, []),
			|worker_names| build_driver(spec, checked, worker_names),
		)
	}

	## Construct a Protocol 28 declaration byte block for sections `[2, 6, 10, 11, 12, 14]`.
	encode_declarations : Boot.ProgramProps -> List(U8)
	encode_declarations = |props| {
		checked = validate_props(props)
		checked.decl_bytes
	}
}

# --- Internal types ---

SendReq(msg) : {
	key : [NoKey, Key(Str)],
	kind : [ReqKind, CmdKind(Effect.Command), AgainKind],
	data : Effect.RequestData,
	progress_ms : U32,
	on_progress : [NoProgress, OnProgress(TeaRuntime.ProgressInfo -> msg)],
	on_result : EngineHost.ServiceOutcome -> Try(msg, [Ignore]),
	local_again : [NoAgain, RunAgain(() -> Try(msg, [Ignore]))],
}

SubReq(msg) : {
	key : Str,
	data : Effect.RequestData,
	on_result : EngineHost.ServiceOutcome -> Try(msg, [Ignore]),
	local_again : [NoAgain, RunAgain(() -> Try(msg, [Ignore]))],
}

MountedListener : {
	event : Str,
	kind : U8,
	policies : U32,
	handler_id : U32,
}

Mounted :: [
	MElem(
		{
			id : U32,
			tag : Str,
			key : [NoKey, Key(Str)],
			attrs : List(TeaRuntime.Attr),
			props : List(TeaRuntime.Prop),
			listeners : List(MountedListener),
			focus_name : TeaRuntime.FocusName,
			children : List(Mounted),
		},
	),
	MText({ id : U32, text : Str }),
	MEmpty({ id : U32 }),
	MLazy({ key : Str, inner : Mounted }),
	MIsland({ id : U32, slot : U32, key : Str, props : List(U8) }),
]

LiveIsland(msg) : {
	slot : U32,
	offsets : StreamRemap.Offsets,
	runner : TeaRuntime.IslandRunner,
	on_emit : List(U8) -> msg,
}

ActiveSub(msg) : {
	key : Str,
	req_id : U64,
	kind : U16,
	handles : List(U64),
	payload : List(U8),
	on_result : EngineHost.ServiceOutcome -> Try(msg, [Ignore]),
}

PendingFx(msg) : {
	req_id : U64,
	latest_key : [NoKey, Key(Str)],
	delivery : [OneShot, Parts, Subscription, OneShotWithProgress],
	on_progress : [NoProgress, OnProgress(TeaRuntime.ProgressInfo -> msg)],
	on_result : EngineHost.ServiceOutcome -> Try(msg, [Ignore]),
}

Counters : {
	moves : U64,
	removes : U64,
	elems : U64,
	attrs : U64,
	textnodes : U64,
	listens : U64,
	settexts : U64,
	turns : U64,
	fx_issued : U64,
	fx_delivered : U64,
	fx_cancelled : U64,
	fx_progress : U64,
	service_cmds : U64,
	props : U64,
	guards : U64,
	comments : U64,
}

CheckedProps : {
	media : List(Str),
	decl_bytes : List(U8),
	snapshot_declarations : List(U8),
}

Encoder : {
	bytes : List(U8),
	counters : Counters,
}

DiffCtx(msg) : {
	enc : Encoder,
	next_node_id : U32,
	next_handler_id : U32,
	next_island_slot : U32,
	handlers : Dict(U64, TeaRuntime.Handler(msg)),
	focus_map : Dict(Str, U32),
	islands : Dict(U32, LiveIsland(msg)),
	emitted_msgs : List(msg),
	island_bytes : List(U8),
	media : List(Str),
	worker_names : List(Str),
}

# --- Namespace constants for embedded islands ---
# TEA owns node IDs [1, island_node_stride) and req IDs [1, island_req_stride).
# Each island slot s >= 1 owns [s * stride, (s + 1) * stride).

island_node_stride : U32
island_node_stride = 1_048_576

island_tpl_stride : U32
island_tpl_stride = 65_536

island_ref_stride : U32
island_ref_stride = 1_048_576

island_req_stride : U64
island_req_stride = 1_000_000_000

# --- Driver construction & Boot/Environment declarations ---

validate_props : Boot.ProgramProps -> CheckedProps
validate_props = |props| {
	if props.zone_days > 7305 {
		crash "contract: ProgramProps.zone_days must be at most 7305"
	}
	media = match Boot.media_catalogue(props.media) {
		Ok(queries) => queries
		Err(err) => crash Boot.format_media_catalogue_error(err)
	}
	decl_bytes = []
		|> put_decl_section(2, encode_str_list(props.storage_keys))
		|> put_decl_section(6, encode_str_list(media))
		|> put_decl_section(10, [props.zone_days.to_u8_wrap(), props.zone_days.shr_zf_wrap(8).to_u8_wrap()])
		|> put_decl_section(11, encode_str_list(props.session_keys))
		|> put_decl_section(12, encode_str_list(props.env_vars))
		|> put_decl_section(14, [0])
	{
		media,
		decl_bytes,
		snapshot_declarations: Environment.snapshot_declarations(props),
	}
}

build_driver : TeaRuntime.ProgramSpec(model, msg), CheckedProps, List(Str) -> Program.Driver(TeaRuntime.State(model, msg))
build_driver = |spec, checked, worker_names| {
	version: TeaRuntime.protocol_version,
	keys: || checked.decl_bytes,
	init: |boot_bytes| run_init(spec, checked, worker_names, boot_bytes),
	event: |state, _buf, wbuf, node_id, handler_id, payload| run_event(spec, checked, worker_names, state, wbuf, node_id, handler_id, payload),
	handles: |state, _buf, wbuf, node_id, handler_id, record, blobs| run_handles(spec, checked, worker_names, state, wbuf, node_id, handler_id, record, blobs),
	collect: |state, req_id, record, handles| run_collect(spec, checked, state, req_id, record, handles),
	settle: |state, _buf, wbuf| run_settle(spec, checked, worker_names, state, wbuf),
}

check_service : List(Str), List(Str), U16, List(U8) -> {}
check_service = |media, worker_names, kind, payload| {
	if kind == Environment.media_kind {
		query = match Environment.media_query(payload) {
			Ok(q) => q
			Err(err) => crash "contract: ${Environment.format_media_query_error(err)}"
		}
		if !media.contains(query) {
			crash "contract: media query ${Str.inspect(query)} is not declared"
		}
	}
	match WorkerRuntime.check(worker_names, kind, payload) {
		Ok(_) => {}
		Err(err) => crash "contract: ${WorkerRuntime.format_check_error(err)}"
	}
}

strip_boot_framing : List(U8) -> List(U8)
strip_boot_framing = |bytes| {
	var $at = 0.U64
	var $env_end = 0.U64
	var $in_framing = Bool.False
	while $at < bytes.len() {
		tag = match bytes.get($at) {
			Ok(t) => t
			Err(_) => return bytes
		}
		len = match ServiceWire.get_u32(bytes, $at + 1) {
			Ok(n) => n.to_u64()
			Err(_) => return bytes
		}
		next = $at + 5 + len
		if next > bytes.len() {
			return bytes
		}
		if !$in_framing and tag <= 12 {
			$env_end = next
			$at = next
		} else if tag == 13 or tag == 14 {
			$in_framing = Bool.True
			$at = next
		} else {
			return bytes
		}
	}
	bytes.take_first($env_end)
}

read_boot_facts : Boot.ProgramProps, List(U8) -> Boot.Facts
read_boot_facts = |props, bytes| {
	if bytes.first() == Ok(13) {
		crash "contract: boot section 1 (location) missing section"
	}
	env_bytes = strip_boot_framing(bytes)
	facts = match Boot.read_environment(env_bytes, props.media) {
		Ok(boot) => boot
		Err(err) => crash Boot.format_environment_error(err)
	}
	match Boot.check_keys(facts, { local_keys: props.storage_keys, session_keys: props.session_keys, env_vars: props.env_vars }) {
		Ok(_) => facts
		Err(err) => crash Boot.format_key_check_error(err)
	}
}

# --- Island runner wrappers ---

unwrap_remap : Try(StreamRemap.RemapResult, StreamRemap.RemapError) -> StreamRemap.RemapResult
unwrap_remap = |res| match res {
	Ok(r) => r
	Err(err) => crash "contract: island stream remap failed: ${Str.inspect(err)}"
}

wrap_engine_island : EngineHost.Driver(st), EngineHost.App(st), StreamRemap.Offsets, StreamRemap.State -> TeaRuntime.IslandRunner
wrap_engine_island = |driver, state, offsets, remap_state| TeaRuntime.IslandRunner.{
	push_props: |props| {
		(s1, raw, _) = (driver.ingress)(state, [], [], 1, props, [])
		r = unwrap_remap(StreamRemap.remap(remap_state, offsets, raw))
		{ next: wrap_engine_island(driver, s1, offsets, r.state), bytes: r.bytes, emitted: r.emitted }
	},
	event: |node_id, handler_id, payload| {
		(s1, raw, _) = (driver.event)(state, [], [], node_id, handler_id, payload)
		r = unwrap_remap(StreamRemap.remap(remap_state, offsets, raw))
		{ next: wrap_engine_island(driver, s1, offsets, r.state), bytes: r.bytes, emitted: r.emitted }
	},
	handles: |node_id, handler_id, record, blobs| {
		(s1, raw, _) = (driver.handles)(state, [], [], node_id, handler_id, record, blobs)
		r = unwrap_remap(StreamRemap.remap(remap_state, offsets, raw))
		{ next: wrap_engine_island(driver, s1, offsets, r.state), bytes: r.bytes, emitted: r.emitted }
	},
	answer: |req_id, record, handles| {
		(s1, raw, _) = (driver.answer)(state, [], [], req_id, record, handles)
		r = unwrap_remap(StreamRemap.remap(remap_state, offsets, raw))
		{ next: wrap_engine_island(driver, s1, offsets, r.state), bytes: r.bytes, emitted: r.emitted }
	},
}

wrap_host_island : Program.Driver(st), st, StreamRemap.Offsets, StreamRemap.State -> TeaRuntime.IslandRunner
wrap_host_island = |driver, state, offsets, remap_state| TeaRuntime.IslandRunner.{
	push_props: |_| { next: wrap_host_island(driver, state, offsets, remap_state), bytes: [], emitted: [] },
	event: |node_id, handler_id, payload| {
		(s1, raw, _) = (driver.event)(state, [], [], node_id, handler_id, payload)
		r = unwrap_remap(StreamRemap.remap(remap_state, offsets, raw))
		{ next: wrap_host_island(driver, s1, offsets, r.state), bytes: r.bytes, emitted: r.emitted }
	},
	handles: |node_id, handler_id, record, blobs| {
		(s1, raw, _) = (driver.handles)(state, [], [], node_id, handler_id, record, blobs)
		r = unwrap_remap(StreamRemap.remap(remap_state, offsets, raw))
		{ next: wrap_host_island(driver, s1, offsets, r.state), bytes: r.bytes, emitted: r.emitted }
	},
	answer: |req_id, record, handles| {
		collected = (driver.collect)(state, req_id, record, handles)
		(s1, raw, _) = (driver.settle)(collected, [], [])
		r = unwrap_remap(StreamRemap.remap(remap_state, offsets, raw))
		{ next: wrap_host_island(driver, s1, offsets, r.state), bytes: r.bytes, emitted: r.emitted }
	},
}

# --- Core lifecycle ---

zero_counters : Counters
zero_counters = {
	moves: 0,
	removes: 0,
	elems: 0,
	attrs: 0,
	textnodes: 0,
	listens: 0,
	settexts: 0,
	turns: 0,
	fx_issued: 0,
	fx_delivered: 0,
	fx_cancelled: 0,
	fx_progress: 0,
	service_cmds: 0,
	props: 0,
	guards: 0,
	comments: 0,
}

pack_handler_key : U32, U32 -> U64
pack_handler_key = |node_id, handler_id| node_id.to_u64().shl_wrap(32) + handler_id.to_u64()

clamp_progress_ms : U32 -> U32
clamp_progress_ms = |ms| if (ms < 16) 16 else ms

make_send_cmd : [NoKey, Key(Str)], Effect.Ask(a, e), U32, [NoProgress, OnProgress(TeaRuntime.ProgressInfo -> msg)], (Try(a, e) -> msg) -> TeaRuntime.Cmd(msg)
make_send_cmd = |key, ask, progress_ms, on_progress, to_msg| match Effect.unwrap_ask(ask) {
	Request({ data, read }) =>
		TeaRuntime.Cmd.Send({
			key,
			kind: ReqKind,
			data,
			progress_ms,
			on_progress,
			on_result: |outcome| Ok(to_msg(read(outcome))),
			local_again: NoAgain,
		})
	Command(cmd) => TeaRuntime.Cmd.Exec(cmd)
	Again(run) =>
		TeaRuntime.Cmd.Send({
			key,
			kind: AgainKind,
			data: {
				kind: 0,
				payload: [],
				handles: [],
				policy: { dispose: Keep, supersede: Cancel, keep_current: Allow, delivery: OneShot, exclusive: 0 },
				local_refusal: None,
			},
			progress_ms: 0,
			on_progress: NoProgress,
			on_result: |_| Err(Ignore),
			local_again: RunAgain(|| Ok(to_msg(run({})))),
		})
}

map_handler : TeaRuntime.Handler(a), (a -> b) -> TeaRuntime.Handler(b)
map_handler = |handler, f| match handler {
	Tap(m) => Tap(f(m))
	Click(g) => Click(|c| f(g(c)))
	Text(g) => Text(|s| f(g(s)))
	Bool(g) => Bool(|b| f(g(b)))
	Key(g) => Key(|k| f(g(k)))
	Size(g) => Size(|sz| f(g(sz)))
	Files(g) => Files(|r| f(g(r)))
	DragOut(g) => DragOut(|d| f(g(d)))
	Pointer(g) => Pointer(|p| f(g(p)))
	Gesture(g) => Gesture(|ag| f(g(ag)))
	PageGesture(g) => PageGesture(|pg| f(g(pg)))
}

run_init : TeaRuntime.ProgramSpec(model, msg), CheckedProps, List(Str), List(U8) -> (TeaRuntime.State(model, msg), List(U8), List(U8))
run_init = |spec, checked, worker_names, boot_bytes| {
	facts = read_boot_facts(spec.props, boot_bytes)
	(model0, init_cmd) = (spec.init)(facts)
	vnode0 = (spec.view)(model0)
	start_ctx : DiffCtx(msg)
	start_ctx = {
		enc: { bytes: List.with_capacity(2048), counters: zero_counters },
		next_node_id: 1,
		next_handler_id: 1,
		next_island_slot: 1,
		handlers: Dict.empty(),
		focus_map: Dict.empty(),
		islands: Dict.empty(),
		emitted_msgs: [],
		island_bytes: [],
		media: checked.media,
		worker_names,
	}
	(mounted0, ctx1) = mount_node(start_ctx, 0, 0, vnode0)
	# Drain any messages emitted synchronously by islands during mount.
	(model1, extra_cmds) = apply_msgs(spec, model0, ctx1.emitted_msgs)
	(mounted1, ctx2) = if ctx1.emitted_msgs.is_empty() {
		(mounted0, ctx1)
	} else {
		diff_node({ ..ctx1, emitted_msgs: [] }, 0, 0, mounted0, (spec.view)(model1))
	}
	all_cmds = if extra_cmds.is_empty() {
		[init_cmd]
	} else {
		[init_cmd].concat(extra_cmds)
	}
	(model2, enc1, next_req1, pending1, init_changed) = run_cmds(spec, checked, worker_names, model1, ctx2.enc, ctx2.focus_map, 1, [], all_cmds)
	(mounted_after_cmds, ctx_after_cmds) =
		if init_changed {
			diff_node({ ..ctx2, enc: enc1, emitted_msgs: [] }, 0, 0, mounted1, (spec.view)(model2))
		} else {
			(mounted1, { ..ctx2, enc: enc1 })
		}
	(enc2, next_req2, subs, guard_on, sub_msgs) = reconcile_subs(checked, worker_names, ctx_after_cmds.enc, next_req1, [], Bool.False, (spec.subscriptions)(model2))
	# If local refusals/agains occurred during init, apply them and re-diff once.
	(final_model, final_mounted, final_ctx, final_req, final_pending, final_subs, final_guard) =
		if sub_msgs.is_empty() {
			(model2, mounted_after_cmds, { ..ctx_after_cmds, enc: enc2 }, next_req2, pending1, subs, guard_on)
		} else {
			(m_after, more_cmds) = apply_msgs(spec, model2, sub_msgs)
			(m_node, c_after) = diff_node({ ..ctx_after_cmds, enc: enc2, emitted_msgs: [] }, 0, 0, mounted_after_cmds, (spec.view)(m_after))
			(m_done, e_done, r_done, p_done, _) = run_cmds(spec, checked, worker_names, m_after, c_after.enc, c_after.focus_map, next_req2, pending1, more_cmds)
			(e_sub, r_sub, s_sub, g_sub, _) = reconcile_subs(checked, worker_names, e_done, r_done, subs, guard_on, (spec.subscriptions)(m_done))
			(m_done, m_node, { ..c_after, enc: e_sub }, r_sub, p_done, s_sub, g_sub)
		}
	out_bytes = merge_batches(final_ctx.enc.bytes, final_ctx.island_bytes)
	state : TeaRuntime.State(model, msg)
	state = {
		model: final_model,
		mounted: final_mounted,
		next_node_id: final_ctx.next_node_id,
		next_handler_id: final_ctx.next_handler_id,
		next_req_id: final_req,
		next_island_slot: final_ctx.next_island_slot,
		handlers: final_ctx.handlers,
		focus_map: final_ctx.focus_map,
		islands: final_ctx.islands,
		pending_island_bytes: [],
		active_subs: final_subs,
		pending_fx: final_pending,
		queued_cmds: [],
		guard_on: final_guard,
		dirty: Bool.False,
		counters: final_ctx.enc.counters,
	}
	(state, out_bytes, write_work_record(init_work_buf(), final_ctx.enc.counters))
}

run_event : TeaRuntime.ProgramSpec(model, msg), CheckedProps, List(Str), TeaRuntime.State(model, msg), List(U8), U32, U32, List(U8) -> (TeaRuntime.State(model, msg), List(U8), List(U8))
run_event = |spec, checked, worker_names, state, wbuf, node_id, handler_id, payload| {
	counters_with_turn = { ..state.counters, turns: state.counters.turns + 1 }
	if node_id >= island_node_stride {
		return route_island_event(spec, checked, worker_names, { ..state, counters: counters_with_turn }, wbuf, node_id, handler_id, payload)
	}
	key = pack_handler_key(node_id, handler_id)
	match state.handlers.get(key) {
		Err(KeyNotFound) => {
			next_state = { ..state, counters: counters_with_turn }
			(next_state, [], write_work_record(wbuf, counters_with_turn))
		}
		Ok(handler) => match decode_event_payload(handler, payload) {
			Err(Ignore) => {
				next_state = { ..state, counters: counters_with_turn }
				(next_state, [], write_work_record(wbuf, counters_with_turn))
			}
			Ok(msg) => apply_turn(spec, checked, worker_names, { ..state, counters: counters_with_turn }, wbuf, [msg], [])
		}
	}
}

run_handles : TeaRuntime.ProgramSpec(model, msg), CheckedProps, List(Str), TeaRuntime.State(model, msg), List(U8), U32, U32, List(U8), List(Box(U64)) -> (TeaRuntime.State(model, msg), List(U8), List(U8))
run_handles = |spec, checked, worker_names, state, wbuf, node_id, handler_id, record, blobs| {
	counters_with_turn = { ..state.counters, turns: state.counters.turns + 1 }
	if node_id >= island_node_stride {
		return route_island_handles(spec, checked, worker_names, { ..state, counters: counters_with_turn }, wbuf, node_id, handler_id, record, blobs)
	}
	key = pack_handler_key(node_id, handler_id)
	match state.handlers.get(key) {
		Err(KeyNotFound) => {
			next_state = { ..state, counters: counters_with_turn }
			(next_state, [], write_work_record(wbuf, counters_with_turn))
		}
		Ok(handler) => match decode_handles_payload(handler, record, blobs) {
			Err(Ignore) => {
				next_state = { ..state, counters: counters_with_turn }
				(next_state, [], write_work_record(wbuf, counters_with_turn))
			}
			Ok(msg) => apply_turn(spec, checked, worker_names, { ..state, counters: counters_with_turn }, wbuf, [msg], [])
		}
	}
}

route_island_event : TeaRuntime.ProgramSpec(model, msg), CheckedProps, List(Str), TeaRuntime.State(model, msg), List(U8), U32, U32, List(U8) -> (TeaRuntime.State(model, msg), List(U8), List(U8))
route_island_event = |spec, checked, worker_names, state, wbuf, host_node, handler_id, payload| {
	slot = host_node // island_node_stride
	match state.islands.get(slot) {
		Err(KeyNotFound) => (state, [], write_work_record(wbuf, state.counters))
		Ok(isl) => {
			child_node = match StreamRemap.route_event_node(isl.offsets, host_node) {
				Ok(n) => n
				Err(OutsideIsland) => return (state, [], write_work_record(wbuf, state.counters))
			}
			step = (isl.runner.event)(child_node, handler_id, payload)
			next_islands = state.islands.insert(slot, { ..isl, runner: step.next })
			emitted = step.emitted.map(isl.on_emit)
			if emitted.is_empty() {
				({ ..state, islands: next_islands }, step.bytes, write_work_record(wbuf, state.counters))
			} else {
				apply_turn(spec, checked, worker_names, { ..state, islands: next_islands }, wbuf, emitted, step.bytes)
			}
		}
	}
}

route_island_handles : TeaRuntime.ProgramSpec(model, msg), CheckedProps, List(Str), TeaRuntime.State(model, msg), List(U8), U32, U32, List(U8), List(Box(U64)) -> (TeaRuntime.State(model, msg), List(U8), List(U8))
route_island_handles = |spec, checked, worker_names, state, wbuf, host_node, handler_id, record, blobs| {
	slot = host_node // island_node_stride
	match state.islands.get(slot) {
		Err(KeyNotFound) => (state, [], write_work_record(wbuf, state.counters))
		Ok(isl) => {
			child_node = match StreamRemap.route_event_node(isl.offsets, host_node) {
				Ok(n) => n
				Err(OutsideIsland) => return (state, [], write_work_record(wbuf, state.counters))
			}
			step = (isl.runner.handles)(child_node, handler_id, record, blobs)
			next_islands = state.islands.insert(slot, { ..isl, runner: step.next })
			emitted = step.emitted.map(isl.on_emit)
			if emitted.is_empty() {
				({ ..state, islands: next_islands }, step.bytes, write_work_record(wbuf, state.counters))
			} else {
				apply_turn(spec, checked, worker_names, { ..state, islands: next_islands }, wbuf, emitted, step.bytes)
			}
		}
	}
}

apply_turn : TeaRuntime.ProgramSpec(model, msg), CheckedProps, List(Str), TeaRuntime.State(model, msg), List(U8), List(msg), List(U8) -> (TeaRuntime.State(model, msg), List(U8), List(U8))
apply_turn = |spec, checked, worker_names, state, wbuf, initial_msgs, prefix_bytes| {
	(model1, cmds1) = apply_msgs(spec, state.model, initial_msgs)
	vnode = (spec.view)(model1)
	pre_island_bytes = merge_batches(state.pending_island_bytes, prefix_bytes)
	diff_ctx : DiffCtx(msg)
	diff_ctx = {
		enc: { bytes: [], counters: state.counters },
		next_node_id: state.next_node_id,
		next_handler_id: state.next_handler_id,
		next_island_slot: state.next_island_slot,
		handlers: state.handlers,
		focus_map: state.focus_map,
		islands: state.islands,
		emitted_msgs: [],
		island_bytes: [],
		media: checked.media,
		worker_names,
	}
	(mounted1, ctx1) = diff_node(diff_ctx, 0, 0, state.mounted, vnode)
	# If diffing/updating an island emitted messages, apply them and diff once more.
	(model2, mounted2, ctx2, cmds2) =
		if ctx1.emitted_msgs.is_empty() {
			(model1, mounted1, ctx1, cmds1)
		} else {
			(m2, more) = apply_msgs(spec, model1, ctx1.emitted_msgs)
			(mn2, c2) = diff_node({ ..ctx1, emitted_msgs: [] }, 0, 0, mounted1, (spec.view)(m2))
			(m2, mn2, c2, cmds1.concat(more))
		}
	# Commands (including REF focus/scroll) run AFTER tree diffing so focus_map is fresh!
	(model3, enc1, next_req1, pending1, cmd_changed) = run_cmds(spec, checked, worker_names, model2, ctx2.enc, ctx2.focus_map, state.next_req_id, state.pending_fx, cmds2)
	(mounted3, ctx3) =
		if cmd_changed {
			diff_node({ ..ctx2, enc: enc1, emitted_msgs: [] }, 0, 0, mounted2, (spec.view)(model3))
		} else {
			(mounted2, { ..ctx2, enc: enc1 })
		}
	(enc2, next_req2, next_subs, next_guard, _sub_msgs) = reconcile_subs(checked, worker_names, ctx3.enc, next_req1, state.active_subs, state.guard_on, (spec.subscriptions)(model3))
	out_bytes = merge_batches(merge_batches(pre_island_bytes, enc2.bytes), ctx3.island_bytes)
	next_state = {
		model: model3,
		mounted: mounted3,
		next_node_id: ctx3.next_node_id,
		next_handler_id: ctx3.next_handler_id,
		next_req_id: next_req2,
		next_island_slot: ctx3.next_island_slot,
		handlers: ctx3.handlers,
		focus_map: ctx3.focus_map,
		islands: ctx3.islands,
		pending_island_bytes: [],
		active_subs: next_subs,
		pending_fx: pending1,
		queued_cmds: state.queued_cmds,
		guard_on: next_guard,
		dirty: Bool.False,
		counters: enc2.counters,
	}
	(next_state, out_bytes, write_work_record(wbuf, enc2.counters))
}

## Collect one service answer without diffing the view yet.
## `settle` flushes all accumulated commands, view diff, and subscriptions once.
run_collect : TeaRuntime.ProgramSpec(model, msg), CheckedProps, TeaRuntime.State(model, msg), U64, List(U8), List(Box(U64)) -> TeaRuntime.State(model, msg)
run_collect = |spec, checked, state, req_id, raw_record, boxes| {
	if req_id >= island_req_stride {
		slot = (req_id // island_req_stride).to_u32_wrap()
		match state.islands.get(slot) {
			Err(KeyNotFound) => return state
			Ok(isl) => {
				child_req = match StreamRemap.route_answer_id(isl.offsets, req_id) {
					Ok(r) => r
					Err(OutsideIsland) => return state
				}
				step = (isl.runner.answer)(child_req, raw_record, boxes)
				next_islands = state.islands.insert(slot, { ..isl, runner: step.next })
				emitted = step.emitted.map(isl.on_emit)
				(next_model, new_cmds) = apply_msgs(spec, state.model, emitted)
				queued = if new_cmds.is_empty() {
					state.queued_cmds
				} else {
					state.queued_cmds.concat(new_cmds)
				}
				return {
					..state,
					model: next_model,
					islands: next_islands,
					pending_island_bytes: merge_batches(state.pending_island_bytes, step.bytes),
					queued_cmds: queued,
					dirty: state.dirty or !emitted.is_empty(),
					counters: { ..state.counters, fx_delivered: state.counters.fx_delivered + 1 },
				}
			}
		}
	}
	record = Environment.prepare_result(checked.snapshot_declarations, raw_record)
	(ended, frame) = match parse_service_answer(record, boxes) {
		Ok(parsed) => parsed
		Err(MalformedAnswer) => return state
	}
	match take_pending_fx(state.pending_fx, req_id, ended) {
		Found(entry, remaining_fx) => {
			(is_progress, res_msg) = match (ended, entry.delivery, entry.on_progress) {
				(Bool.False, OneShot, OnProgress(on_p)) | (Bool.False, OneShotWithProgress, OnProgress(on_p)) =>
					match decode_transfer_progress(frame) {
						Ok(info) => (Bool.True, Ok(on_p(info)))
						Err(NotProgress) => (Bool.False, (entry.on_result)(Update(frame)))
					}
				(Bool.False, OneShot, NoProgress) | (Bool.False, OneShotWithProgress, NoProgress) =>
					(Bool.False, (entry.on_result)(Update(frame)))
				_ => (Bool.False, (entry.on_result)(Answered(frame)))
			}
			counters1 =
				if is_progress {
					{ ..state.counters, fx_progress: state.counters.fx_progress + 1 }
				} else {
					{ ..state.counters, fx_delivered: state.counters.fx_delivered + 1 }
				}
			match res_msg {
				Ok(msg) => {
					(next_model, cmd) = (spec.update)(state.model, msg)
					next_cmds = match cmd {
						TeaRuntime.Cmd.None => state.queued_cmds
						_ => state.queued_cmds.append(cmd)
					}
					{ ..state, model: next_model, pending_fx: remaining_fx, queued_cmds: next_cmds, dirty: Bool.True, counters: counters1 }
				}
				Err(Ignore) => { ..state, pending_fx: remaining_fx, counters: counters1 }
			}
		}
		Missing => {
			counters1 = { ..state.counters, fx_delivered: state.counters.fx_delivered + 1 }
			match take_active_sub(state.active_subs, req_id, ended) {
				Found(entry, remaining_subs) =>
					match (entry.on_result)(Answered(frame)) {
						Ok(msg) => {
							(next_model, cmd) = (spec.update)(state.model, msg)
							next_cmds = match cmd {
								TeaRuntime.Cmd.None => state.queued_cmds
								_ => state.queued_cmds.append(cmd)
							}
							{ ..state, model: next_model, active_subs: remaining_subs, queued_cmds: next_cmds, dirty: Bool.True, counters: counters1 }
						}
						Err(Ignore) => { ..state, active_subs: remaining_subs, counters: counters1 }
					}
				Missing => { ..state, counters: counters1 }
			}
		}
	}
}

run_settle : TeaRuntime.ProgramSpec(model, msg), CheckedProps, List(Str), TeaRuntime.State(model, msg), List(U8) -> (TeaRuntime.State(model, msg), List(U8), List(U8))
run_settle = |spec, checked, worker_names, state, wbuf| {
	counters_with_turn = { ..state.counters, turns: state.counters.turns + 1 }
	if !state.dirty {
		(model1, enc1, next_req1, pending1, _) = run_cmds(spec, checked, worker_names, state.model, { bytes: [], counters: counters_with_turn }, state.focus_map, state.next_req_id, state.pending_fx, state.queued_cmds)
		flushed_bytes = merge_batches(enc1.bytes, state.pending_island_bytes)
		next_state = { ..state, model: model1, pending_island_bytes: [], next_req_id: next_req1, pending_fx: pending1, queued_cmds: [], counters: enc1.counters }
		return (next_state, flushed_bytes, write_work_record(wbuf, enc1.counters))
	}
	vnode = (spec.view)(state.model)
	diff_ctx : DiffCtx(msg)
	diff_ctx = {
		enc: { bytes: [], counters: counters_with_turn },
		next_node_id: state.next_node_id,
		next_handler_id: state.next_handler_id,
		next_island_slot: state.next_island_slot,
		handlers: state.handlers,
		focus_map: state.focus_map,
		islands: state.islands,
		emitted_msgs: [],
		island_bytes: [],
		media: checked.media,
		worker_names,
	}
	(mounted1, ctx1) = diff_node(diff_ctx, 0, 0, state.mounted, vnode)
	(model1, mounted2, ctx2, extra_cmds) =
		if ctx1.emitted_msgs.is_empty() {
			(state.model, mounted1, ctx1, [])
		} else {
			(m1, more) = apply_msgs(spec, state.model, ctx1.emitted_msgs)
			(mn1, c1) = diff_node({ ..ctx1, emitted_msgs: [] }, 0, 0, mounted1, (spec.view)(m1))
			(m1, mn1, c1, more)
		}
	all_cmds = if extra_cmds.is_empty() {
		state.queued_cmds
	} else {
		state.queued_cmds.concat(extra_cmds)
	}
	# Execute accumulated commands AFTER view diff so REF focus commands see the new focus_map!
	(model2, enc1, next_req1, pending1, cmd_changed) = run_cmds(spec, checked, worker_names, model1, ctx2.enc, ctx2.focus_map, state.next_req_id, state.pending_fx, all_cmds)
	(mounted3, ctx3) =
		if cmd_changed {
			diff_node({ ..ctx2, enc: enc1, emitted_msgs: [] }, 0, 0, mounted2, (spec.view)(model2))
		} else {
			(mounted2, { ..ctx2, enc: enc1 })
		}
	(enc2, next_req2, next_subs, next_guard, _) = reconcile_subs(checked, worker_names, ctx3.enc, next_req1, state.active_subs, state.guard_on, (spec.subscriptions)(model2))
	out_bytes = merge_batches(merge_batches(state.pending_island_bytes, enc2.bytes), ctx3.island_bytes)
	next_state = {
		model: model2,
		mounted: mounted3,
		next_node_id: ctx3.next_node_id,
		next_handler_id: ctx3.next_handler_id,
		next_req_id: next_req2,
		next_island_slot: ctx3.next_island_slot,
		handlers: ctx3.handlers,
		focus_map: ctx3.focus_map,
		islands: ctx3.islands,
		pending_island_bytes: [],
		active_subs: next_subs,
		pending_fx: pending1,
		queued_cmds: [],
		guard_on: next_guard,
		dirty: Bool.False,
		counters: enc2.counters,
	}
	(next_state, out_bytes, write_work_record(wbuf, enc2.counters))
}

apply_msgs : TeaRuntime.ProgramSpec(model, msg), model, List(msg) -> (model, List(TeaRuntime.Cmd(msg)))
apply_msgs = |spec, start_model, msgs| {
	var $model = start_model
	var $cmds = []
	for msg in msgs {
		(next_m, cmd) = (spec.update)($model, msg)
		$model = next_m
		match cmd {
			TeaRuntime.Cmd.None => {}
			_ => {
				$cmds = $cmds.append(cmd)
			}
		}
	}
	($model, $cmds)
}

# --- Mounting, Diffing & Removal ---

mounted_id : Mounted -> U32
mounted_id = |m| match m {
	MElem({ id, .. }) => id
	MText({ id, .. }) => id
	MEmpty({ id }) => id
	MLazy({ inner, .. }) => mounted_id(inner)
	MIsland({ id, .. }) => id
}

mounted_key : Mounted -> [NoKey, Key(Str)]
mounted_key = |m| match m {
	MElem({ key, .. }) => key
	MIsland({ key, .. }) => Key(key)
	MLazy(_) | MText(_) | MEmpty(_) => NoKey
}

vnode_key : TeaRuntime.VNode(msg) -> [NoKey, Key(Str)]
vnode_key = |v| match v {
	TeaRuntime.VNode.Elem({ key, .. }) => key
	TeaRuntime.VNode.Island({ key, .. }) => Key(key)
	TeaRuntime.VNode.Lazy(_, _) | TeaRuntime.VNode.Text(_) | TeaRuntime.VNode.Empty | TeaRuntime.VNode.Fragment(_) => NoKey
}

flatten_children : List(TeaRuntime.VNode(msg)) -> List(TeaRuntime.VNode(msg))
flatten_children = |items| {
	if !has_fragment(items) {
		return items
	}
	var $out = List.with_capacity(items.len())
	for item in items {
		match item {
			TeaRuntime.VNode.Fragment(inner) => {
				$out = $out.concat(flatten_children(inner))
			}
			other => {
				$out = $out.append(other)
			}
		}
	}
	$out
}

has_fragment : List(TeaRuntime.VNode(msg)) -> Bool
has_fragment = |items| {
	var $i = 0.U64
	while $i < items.len() {
		match items.get($i) {
			Ok(TeaRuntime.VNode.Fragment(_)) => return Bool.True
			_ => {}
		}
		$i = $i + 1
	}
	Bool.False
}

same_node_kind : Mounted, TeaRuntime.VNode(msg) -> Bool
same_node_kind = |m, v| match (m, v) {
	(MText(_), TeaRuntime.VNode.Text(_)) => Bool.True
	(MEmpty(_), TeaRuntime.VNode.Empty) => Bool.True
	(MElem(o), TeaRuntime.VNode.Elem(n)) => o.tag == n.tag
	(MLazy(_), TeaRuntime.VNode.Lazy(_, _)) => Bool.True
	(MIsland(o), TeaRuntime.VNode.Island(n)) => o.key == n.key
	_ => Bool.False
}

mount_node : DiffCtx(msg), U32, U32, TeaRuntime.VNode(msg) -> (Mounted, DiffCtx(msg))
mount_node = |ctx, parent_id, before_id, vnode| match vnode {
	TeaRuntime.VNode.Text(content) => {
		id = ctx.next_node_id
		enc1 = emit_textnode(ctx.enc, id, parent_id, before_id, content)
		(MText({ id, text: content }), { ..ctx, enc: enc1, next_node_id: id + 1 })
	}
	TeaRuntime.VNode.Empty => {
		id = ctx.next_node_id
		enc1 = emit_comment(ctx.enc, id, parent_id, before_id)
		(MEmpty({ id: id }), { ..ctx, enc: enc1, next_node_id: id + 1 })
	}
	TeaRuntime.VNode.Fragment(items) => match flatten_children(items) {
		[] => mount_node(ctx, parent_id, before_id, TeaRuntime.VNode.Empty)
		[single] => mount_node(ctx, parent_id, before_id, single)
		many => mount_node(ctx, parent_id, before_id, TeaRuntime.elem({ tag: "ui-vstack", key: NoKey, attrs: [], props: [], listeners: [], focus_name: Unnamed, children: many }))
	}
	TeaRuntime.VNode.Lazy(key, thunk) => {
		(inner, ctx1) = mount_node(ctx, parent_id, before_id, thunk())
		(MLazy({ key, inner }), ctx1)
	}
	TeaRuntime.VNode.Island({ key, props, mount, on_emit }) => {
		id = ctx.next_node_id
		slot = ctx.next_island_slot
		enc0 = emit_elem(ctx.enc, id, parent_id, before_id, "ui-vstack")
		enc1 = enc0
			|> emit_attr_set(id, "align", "fill")
			|> emit_attr_set(id, "width", "fill")
			|> emit_attr_set(id, "height", "fill")
		offsets : StreamRemap.Offsets
		offsets = {
			parent_node_id: id,
			node_offset: slot * island_node_stride,
			template_offset: slot * island_tpl_stride,
			ref_offset: slot * island_ref_stride,
			req_offset: slot.to_u64() * island_req_stride,
			emit_cmd_kind: Intercept(TeaRuntime.island_emit_kind),
		}
		step = mount(offsets, props)
		live : LiveIsland(msg)
		live = { slot, offsets, runner: step.next, on_emit }
		new_msgs = step.emitted.map(on_emit)
		(
			MIsland({ id, slot, key, props }),
			{
				..ctx,
				enc: enc1,
				next_node_id: id + 1,
				next_island_slot: slot + 1,
				islands: ctx.islands.insert(slot, live),
				emitted_msgs: if (new_msgs.is_empty()) ctx.emitted_msgs else ctx.emitted_msgs.concat(new_msgs),
				island_bytes: merge_batches(ctx.island_bytes, step.bytes),
			},
		)
	}
	TeaRuntime.VNode.Elem({ tag, key, attrs, props, listeners, focus_name, children }) => {
		id = ctx.next_node_id
		var $enc = emit_elem(ctx.enc, id, parent_id, before_id, tag)
		for attr in attrs {
			$enc = emit_attr_set($enc, id, attr.name, attr.value)
		}
		for prop in props {
			$enc = emit_prop($enc, id, prop.id, prop.value)
		}
		var $next_hid = ctx.next_handler_id
		var $handlers = ctx.handlers
		var $mounted_listeners = List.with_capacity(listeners.len())
		for listener in listeners {
			hid = $next_hid
			$next_hid = hid + 1
			$enc = emit_listen($enc, id, hid, listener.event, listener.kind, listener.policies)
			$mounted_listeners = $mounted_listeners.append({ event: listener.event, kind: listener.kind, policies: listener.policies, handler_id: hid })
			$handlers = $handlers.insert(pack_handler_key(id, hid), listener.handler)
		}
		focus_map1 = set_focus_name(ctx.focus_map, id, Unnamed, focus_name)
		var $cur = {
			..ctx,
			enc: $enc,
			next_node_id: id + 1,
			next_handler_id: $next_hid,
			handlers: $handlers,
			focus_map: focus_map1,
		}
		flat_children = flatten_children(children)
		var $mounted_children = List.with_capacity(flat_children.len())
		for child in flat_children {
			(mchild, next_cur) = mount_node($cur, id, 0, child)
			$mounted_children = $mounted_children.append(mchild)
			$cur = next_cur
		}
		(
			MElem({
				id,
				tag,
				key,
				attrs,
				props,
				listeners: $mounted_listeners,
				focus_name,
				children: $mounted_children,
			}),
			$cur,
		)
	}
}

remove_mounted : DiffCtx(msg), Mounted -> DiffCtx(msg)
remove_mounted = |ctx, node| {
	ctx_clean = drop_mounted_state(ctx, node)
	{ ..ctx_clean, enc: emit_remove(ctx_clean.enc, mounted_id(node)) }
}

drop_mounted_state : DiffCtx(msg), Mounted -> DiffCtx(msg)
drop_mounted_state = |ctx, node| match node {
	MText(_) | MEmpty(_) => ctx
	MLazy({ inner, .. }) => drop_mounted_state(ctx, inner)
	MIsland({ slot, .. }) => { ..ctx, islands: ctx.islands.remove(slot) }
	MElem({ id, listeners, focus_name, children, .. }) => {
		var $handlers = ctx.handlers
		for l in listeners {
			$handlers = $handlers.remove(pack_handler_key(id, l.handler_id))
		}
		focus_map1 = set_focus_name(ctx.focus_map, id, focus_name, Unnamed)
		var $cur = { ..ctx, handlers: $handlers, focus_map: focus_map1 }
		for child in children {
			$cur = drop_mounted_state($cur, child)
		}
		$cur
	}
}

set_focus_name : Dict(Str, U32), U32, TeaRuntime.FocusName, TeaRuntime.FocusName -> Dict(Str, U32)
set_focus_name = |focus_map, node_id, old_name, new_name| {
	if old_name == new_name {
		return focus_map
	}
	removed = match old_name {
		Unnamed => focus_map
		Named(name) =>
			if focus_map.get(name) == Ok(node_id) {
				focus_map.remove(name)
			} else {
				focus_map
			}
	}
	match new_name {
		Unnamed | Named("") => removed
		Named(name) => removed.insert(name, node_id)
	}
}

diff_node : DiffCtx(msg), U32, U32, Mounted, TeaRuntime.VNode(msg) -> (Mounted, DiffCtx(msg))
diff_node = |ctx, parent_id, next_sibling_id, old_node, new_node| match (old_node, new_node) {
	(MText({ id, text: old_text }), TeaRuntime.VNode.Text(new_text)) =>
		if old_text == new_text {
			(old_node, ctx)
		} else {
			(MText({ id, text: new_text }), { ..ctx, enc: emit_settext(ctx.enc, id, new_text) })
		}
	(MEmpty(_), TeaRuntime.VNode.Empty) => (old_node, ctx)
	(MLazy({ key: old_key, inner: old_inner }), TeaRuntime.VNode.Lazy(new_key, new_thunk)) =>
		if old_key == new_key {
			# O(1) memoized skip: thunk is NOT called and 0 bytes are emitted.
			(old_node, ctx)
		} else {
			(next_inner, ctx1) = diff_node(ctx, parent_id, next_sibling_id, old_inner, new_thunk())
			(MLazy({ key: new_key, inner: next_inner }), ctx1)
		}
	(MIsland(old), TeaRuntime.VNode.Island(new)) if old.key == new.key => {
		match ctx.islands.get(old.slot) {
			Err(KeyNotFound) => {
				ctx1 = remove_mounted(ctx, old_node)
				mount_node(ctx1, parent_id, next_sibling_id, new_node)
			}
			Ok(isl) => {
				if old.props == new.props {
					(old_node, { ..ctx, islands: ctx.islands.insert(old.slot, { ..isl, on_emit: new.on_emit }) })
				} else {
					step = (isl.runner.push_props)(new.props)
					new_msgs = step.emitted.map(new.on_emit)
					(
						MIsland({ ..old, props: new.props }),
						{
							..ctx,
							islands: ctx.islands.insert(old.slot, { ..isl, runner: step.next, on_emit: new.on_emit }),
							emitted_msgs: if (new_msgs.is_empty()) ctx.emitted_msgs else ctx.emitted_msgs.concat(new_msgs),
							island_bytes: merge_batches(ctx.island_bytes, step.bytes),
						},
					)
				}
			}
		}
	}
	(MElem(old), TeaRuntime.VNode.Elem(new)) if old.tag == new.tag => {
		id = old.id
		enc1 = diff_attrs(ctx.enc, id, old.attrs, new.attrs)
		enc2 = diff_props(enc1, id, old.props, new.props)
		(enc3, next_hid, mounted_listeners, handlers1) = diff_listeners(enc2, id, ctx.next_handler_id, ctx.handlers, old.listeners, new.listeners)
		focus_map1 = set_focus_name(ctx.focus_map, id, old.focus_name, new.focus_name)
		ctx1 = { ..ctx, enc: enc3, next_handler_id: next_hid, handlers: handlers1, focus_map: focus_map1 }
		(mounted_children, ctx2) = diff_children(ctx1, id, old.children, flatten_children(new.children))
		(
			MElem({
				id,
				tag: new.tag,
				key: new.key,
				attrs: new.attrs,
				props: new.props,
				listeners: mounted_listeners,
				focus_name: new.focus_name,
				children: mounted_children,
			}),
			ctx2,
		)
	}
	_ => {
		# Emit REMOVE before mounting the replacement at `next_sibling_id` so the host's
		# `FocusSuccession` sees `leavesPlace` before `takesPlace` and preserves focus & IME edits.
		ctx1 = remove_mounted(ctx, old_node)
		mount_node(ctx1, parent_id, next_sibling_id, new_node)
	}
}

diff_attrs : Encoder, U32, List(TeaRuntime.Attr), List(TeaRuntime.Attr) -> Encoder
diff_attrs = |enc, node_id, old_attrs, new_attrs| {
	if attrs_identical(old_attrs, new_attrs) {
		return enc
	}
	var $enc = enc
	for attr in new_attrs {
		match find_attr(old_attrs, attr.name) {
			Ok(old_val) if old_val == attr.value => {}
			_ => {
				$enc = emit_attr_set($enc, node_id, attr.name, attr.value)
			}
		}
	}
	for old_attr in old_attrs {
		if !has_attr(new_attrs, old_attr.name) {
			$enc = emit_attr_remove($enc, node_id, old_attr.name)
		}
	}
	$enc
}

attrs_identical : List(TeaRuntime.Attr), List(TeaRuntime.Attr) -> Bool
attrs_identical = |a, b| {
	if a.len() != b.len() {
		return Bool.False
	}
	var $i = 0.U64
	while $i < a.len() {
		match (a.get($i), b.get($i)) {
			(Ok(x), Ok(y)) if x.name == y.name and x.value == y.value => {}
			_ => return Bool.False
		}
		$i = $i + 1
	}
	Bool.True
}

find_attr : List(TeaRuntime.Attr), Str -> Try(Str, [NotFound])
find_attr = |attrs, name| {
	var $i = 0.U64
	while $i < attrs.len() {
		match attrs.get($i) {
			Ok(a) if a.name == name => return Ok(a.value)
			_ => {}
		}
		$i = $i + 1
	}
	Err(NotFound)
}

has_attr : List(TeaRuntime.Attr), Str -> Bool
has_attr = |attrs, name| match find_attr(attrs, name) {
	Ok(_) => Bool.True
	Err(_) => Bool.False
}

diff_props : Encoder, U32, List(TeaRuntime.Prop), List(TeaRuntime.Prop) -> Encoder
diff_props = |enc, node_id, old_props, new_props| {
	if props_identical(old_props, new_props) {
		return enc
	}
	var $enc = enc
	for prop in new_props {
		match find_prop(old_props, prop.id) {
			Ok(old_val) if old_val == prop.value => {}
			_ => {
				$enc = emit_prop($enc, node_id, prop.id, prop.value)
			}
		}
	}
	for old_prop in old_props {
		if !has_prop(new_props, old_prop.id) {
			$enc = emit_attr_remove($enc, node_id, prop_attr_name(old_prop.id))
		}
	}
	$enc
}

props_identical : List(TeaRuntime.Prop), List(TeaRuntime.Prop) -> Bool
props_identical = |a, b| {
	if a.len() != b.len() {
		return Bool.False
	}
	var $i = 0.U64
	while $i < a.len() {
		match (a.get($i), b.get($i)) {
			(Ok(x), Ok(y)) if x.id == y.id and x.value == y.value => {}
			_ => return Bool.False
		}
		$i = $i + 1
	}
	Bool.True
}

find_prop : List(TeaRuntime.Prop), U8 -> Try(Str, [NotFound])
find_prop = |props, id| {
	var $i = 0.U64
	while $i < props.len() {
		match props.get($i) {
			Ok(p) if p.id == id => return Ok(p.value)
			_ => {}
		}
		$i = $i + 1
	}
	Err(NotFound)
}

has_prop : List(TeaRuntime.Prop), U8 -> Bool
has_prop = |props, id| match find_prop(props, id) {
	Ok(_) => Bool.True
	Err(_) => Bool.False
}

prop_attr_name : U8 -> Str
prop_attr_name = |prop_id| match prop_id {
	2 => "checked"
	4 => "keymap-down"
	5 => "keymap-up"
	_ => "value"
}

## Reconcile listeners on an existing element:
## - Same `(event, kind, policies)` -> keep host `handler_id` (0 bytes emitted!), swap handler in Dict.
## - Removed `(event)` -> delete from Dict AND emit `UNLISTEN` (opcode 38).
## - New or changed `(kind, policies)` -> allocate `handler_id` and emit `LISTEN` (opcode 11).
diff_listeners : Encoder, U32, U32, Dict(U64, TeaRuntime.Handler(msg)), List(MountedListener), List(TeaRuntime.Listener(msg)) -> (Encoder, U32, List(MountedListener), Dict(U64, TeaRuntime.Handler(msg)))
diff_listeners = |enc, node_id, next_hid, handlers, old_listeners, new_listeners| {
	if old_listeners.is_empty() and new_listeners.is_empty() {
		return (enc, next_hid, old_listeners, handlers)
	}
	if listeners_same_shape(old_listeners, new_listeners) {
		var $h = handlers
		var $i = 0.U64
		while $i < new_listeners.len() {
			match (old_listeners.get($i), new_listeners.get($i)) {
				(Ok(old_l), Ok(new_l)) => {
					$h = $h.insert(pack_handler_key(node_id, old_l.handler_id), new_l.handler)
				}
				_ => {}
			}
			$i = $i + 1
		}
		return (enc, next_hid, old_listeners, $h)
	}
	var $enc = enc
	var $hid = next_hid
	var $h = handlers
	# Remove old listeners whose exact (event, kind, policies) disappeared.
	for old_l in old_listeners {
		still_kept = has_listener_exact(new_listeners, old_l.event, old_l.kind, old_l.policies)
		if !still_kept {
			$h = $h.remove(pack_handler_key(node_id, old_l.handler_id))
			if !has_listener_event(new_listeners, old_l.event) {
				$enc = emit_unlisten($enc, node_id, old_l.event)
			}
		}
	}
	var $mounted = List.with_capacity(new_listeners.len())
	for new_l in new_listeners {
		match find_mounted_listener(old_listeners, new_l.event, new_l.kind, new_l.policies) {
			Ok(existing_hid) => {
				$mounted = $mounted.append({ event: new_l.event, kind: new_l.kind, policies: new_l.policies, handler_id: existing_hid })
				$h = $h.insert(pack_handler_key(node_id, existing_hid), new_l.handler)
			}
			Err(NotFound) => {
				id = $hid
				$hid = id + 1
				$enc = emit_listen($enc, node_id, id, new_l.event, new_l.kind, new_l.policies)
				$mounted = $mounted.append({ event: new_l.event, kind: new_l.kind, policies: new_l.policies, handler_id: id })
				$h = $h.insert(pack_handler_key(node_id, id), new_l.handler)
			}
		}
	}
	($enc, $hid, $mounted, $h)
}

listeners_same_shape : List(MountedListener), List(TeaRuntime.Listener(msg)) -> Bool
listeners_same_shape = |old_ls, new_ls| {
	if old_ls.len() != new_ls.len() {
		return Bool.False
	}
	var $i = 0.U64
	while $i < old_ls.len() {
		match (old_ls.get($i), new_ls.get($i)) {
			(Ok(o), Ok(n)) if o.event == n.event and o.kind == n.kind and o.policies == n.policies => {}
			_ => return Bool.False
		}
		$i = $i + 1
	}
	Bool.True
}

has_listener_exact : List(TeaRuntime.Listener(msg)), Str, U8, U32 -> Bool
has_listener_exact = |listeners, event, kind, policies| {
	var $i = 0.U64
	while $i < listeners.len() {
		match listeners.get($i) {
			Ok(l) if l.event == event and l.kind == kind and l.policies == policies => return Bool.True
			_ => {}
		}
		$i = $i + 1
	}
	Bool.False
}

has_listener_event : List(TeaRuntime.Listener(msg)), Str -> Bool
has_listener_event = |listeners, event| {
	var $i = 0.U64
	while $i < listeners.len() {
		match listeners.get($i) {
			Ok(l) if l.event == event => return Bool.True
			_ => {}
		}
		$i = $i + 1
	}
	Bool.False
}

find_mounted_listener : List(MountedListener), Str, U8, U32 -> Try(U32, [NotFound])
find_mounted_listener = |listeners, event, kind, policies| {
	var $i = 0.U64
	while $i < listeners.len() {
		match listeners.get($i) {
			Ok(l) if l.event == event and l.kind == kind and l.policies == policies => return Ok(l.handler_id)
			_ => {}
		}
		$i = $i + 1
	}
	Err(NotFound)
}

# --- Sibling diffing (unkeyed fast path + keyed two-ended LIS algorithm) ---

diff_children : DiffCtx(msg), U32, List(Mounted), List(TeaRuntime.VNode(msg)) -> (List(Mounted), DiffCtx(msg))
diff_children = |ctx, parent_id, old_children, new_children| {
	if old_children.is_empty() and new_children.is_empty() {
		return ([], ctx)
	}
	if has_any_key_mounted(old_children) or has_any_key_vnode(new_children) {
		return diff_children_keyed(ctx, parent_id, old_children, new_children)
	}
	old_len = old_children.len()
	new_len = new_children.len()
	common = if (old_len < new_len) old_len else new_len
	var $cur = ctx
	var $out = List.with_capacity(new_len)
	var $i = 0.U64
	while $i < common {
		match (old_children.get($i), new_children.get($i)) {
			(Ok(old_c), Ok(new_c)) => {
				next_sib = match old_children.get($i + 1) {
					Ok(next_c) => mounted_id(next_c)
					Err(_) => 0
				}
				(mchild, next_cur) = diff_node($cur, parent_id, next_sib, old_c, new_c)
				$out = $out.append(mchild)
				$cur = next_cur
			}
			_ => {}
		}
		$i = $i + 1
	}
	while $i < new_len {
		match new_children.get($i) {
			Ok(new_c) => {
				(mchild, next_cur) = mount_node($cur, parent_id, 0, new_c)
				$out = $out.append(mchild)
				$cur = next_cur
			}
			_ => {}
		}
		$i = $i + 1
	}
	var $r = common
	while $r < old_len {
		match old_children.get($r) {
			Ok(old_c) => {
				$cur = remove_mounted($cur, old_c)
			}
			_ => {}
		}
		$r = $r + 1
	}
	($out, $cur)
}

## Two-ended prefix/suffix scan + Longest Increasing Subsequence (LIS) minimal MOVE algorithm
## (same approach popularized by Inferno and Joy).
diff_children_keyed : DiffCtx(msg), U32, List(Mounted), List(TeaRuntime.VNode(msg)) -> (List(Mounted), DiffCtx(msg))
diff_children_keyed = |ctx, parent_id, old_children, new_children| {
	old_len = old_children.len()
	new_len = new_children.len()
	var $cur = ctx
	var $prefix = List.with_capacity(new_len)
	var $rev_suffix = []

	var $start = 0.U64
	var $old_end = old_len.to_i64_wrap() - 1
	var $new_end = new_len.to_i64_wrap() - 1

	# 1. Scan matching prefix.
	while $start.to_i64_wrap() <= $old_end and $start.to_i64_wrap() <= $new_end {
		match (old_children.get($start), new_children.get($start)) {
			(Ok(old_c), Ok(new_c)) if can_match_keyed(old_c, new_c) => {
				next_sib = match old_children.get($start + 1) {
					Ok(next_c) => mounted_id(next_c)
					Err(_) => 0
				}
				(mchild, next_cur) = diff_node($cur, parent_id, next_sib, old_c, new_c)
				$prefix = $prefix.append(mchild)
				$cur = next_cur
				$start = $start + 1
			}
			_ => break
		}
	}

	# 2. Scan matching suffix.
	while $old_end >= $start.to_i64_wrap() and $new_end >= $start.to_i64_wrap() {
		match (old_children.get($old_end.to_u64_wrap()), new_children.get($new_end.to_u64_wrap())) {
			(Ok(old_c), Ok(new_c)) if can_match_keyed(old_c, new_c) => {
				next_sib = match $rev_suffix.last() {
					Ok(next_c) => mounted_id(next_c)
					Err(_) => 0
				}
				(mchild, next_cur) = diff_node($cur, parent_id, next_sib, old_c, new_c)
				$rev_suffix = $rev_suffix.append(mchild)
				$cur = next_cur
				$old_end = $old_end - 1
				$new_end = $new_end - 1
			}
			_ => break
		}
	}

	suffix = reverse_mounted($rev_suffix)
	suffix_anchor = match suffix.first() {
		Ok(first_s) => mounted_id(first_s)
		Err(_) => 0
	}

	# 3. Fast path: all old matched -> mount inserted new middle nodes before suffix_anchor.
	if $start.to_i64_wrap() > $old_end {
		var $mid = []
		var $ni = $start
		while $ni.to_i64_wrap() <= $new_end {
			match new_children.get($ni) {
				Ok(new_c) => {
					(mchild, next_cur) = mount_node($cur, parent_id, suffix_anchor, new_c)
					$mid = $mid.append(mchild)
					$cur = next_cur
				}
				_ => {}
			}
			$ni = $ni + 1
		}
		return ($prefix.concat($mid).concat(suffix), $cur)
	}

	# 4. Fast path: all new matched -> remove remaining old middle nodes.
	if $start.to_i64_wrap() > $new_end {
		var $oi = $start
		while $oi.to_i64_wrap() <= $old_end {
			match old_children.get($oi) {
				Ok(old_c) => {
					$cur = remove_mounted($cur, old_c)
				}
				_ => {}
			}
			$oi = $oi + 1
		}
		return ($prefix.concat(suffix), $cur)
	}

	# 5. General middle slice with LIS minimal MOVEs.
	old_mid_len = ($old_end - $start.to_i64_wrap() + 1).to_u64_wrap()
	new_mid_len = ($new_end - $start.to_i64_wrap() + 1).to_u64_wrap()

	# Index keyed new middle items -> list of positions (handles duplicate keys gracefully).
	empty_keys : Dict(Str, List(U64))
	empty_keys = Dict.with_capacity(new_mid_len)
	var $key_to_positions = empty_keys
	var $j = 0.U64
	while $j < new_mid_len {
		match new_children.get($start + $j) {
			Ok(new_c) => match vnode_key(new_c) {
				Key(k) => {
					prev = $key_to_positions.get(k) ?? []
					$key_to_positions = $key_to_positions.insert(k, prev.append($j))
				}
				NoKey => {}
			}
			_ => {}
		}
		$j = $j + 1
	}

	# source[new_idx] = old_idx + 1 if matched, 0 if freshly mounted.
	var $source = List.repeat(0.U64, new_mid_len)
	var $new_claimed = List.repeat(Bool.False, new_mid_len)
	empty_patched : Dict(U64, Mounted)
	empty_patched = Dict.with_capacity(new_mid_len)
	var $patched = empty_patched
	var $moved = Bool.False
	var $max_new_pos = 0.U64

	var $oi = 0.U64
	while $oi < old_mid_len {
		match old_children.get($start + $oi) {
			Ok(old_c) => {
				found_pos = match mounted_key(old_c) {
					Key(k) => find_unclaimed_by_key($key_to_positions, $new_claimed, new_children, $start, old_c, k)
					NoKey => find_unclaimed_unkeyed($new_claimed, new_children, $start, new_mid_len, old_c)
				}
				match found_pos {
					Ok(nj) => {
						$new_claimed = set_bool($new_claimed, nj, Bool.True)
						$source = set_u64($source, nj, $oi + 1)
						if nj >= $max_new_pos {
							$max_new_pos = nj
						} else {
							$moved = Bool.True
						}
						match new_children.get($start + nj) {
							Ok(new_c) => {
								next_sib = match old_children.get($start + $oi + 1) {
									Ok(next_c) => mounted_id(next_c)
									Err(_) => 0
								}
								(mchild, next_cur) = diff_node($cur, parent_id, next_sib, old_c, new_c)
								$patched = $patched.insert(nj, mchild)
								$cur = next_cur
							}
							_ => {}
						}
					}
					Err(NotFound) => {
						$cur = remove_mounted($cur, old_c)
					}
				}
			}
			_ => {}
		}
		$oi = $oi + 1
	}

	# Compute LIS over the non-zero values of `source` only if reordering actually occurred.
	keep_in_place = if ($moved) lis_mask($source) else List.repeat(Bool.True, new_mid_len)

	# Walk backwards so `anchor` is always the already-placed right neighbor.
	var $anchor = suffix_anchor
	var $rev_mid = List.with_capacity(new_mid_len)
	var $idx_i = new_mid_len.to_i64_wrap() - 1
	while $idx_i >= 0 {
		nj = $idx_i.to_u64_wrap()
		src = $source.get(nj) ?? 0
		if src == 0 {
			match new_children.get($start + nj) {
				Ok(new_c) => {
					(mchild, next_cur) = mount_node($cur, parent_id, $anchor, new_c)
					$cur = next_cur
					$anchor = mounted_id(mchild)
					$rev_mid = $rev_mid.append(mchild)
				}
				_ => {}
			}
		} else {
			match $patched.get(nj) {
				Ok(mchild) => {
					id = mounted_id(mchild)
					if $moved and !(keep_in_place.get(nj) ?? Bool.False) {
						$cur = { ..$cur, enc: emit_move($cur.enc, id, $anchor) }
					}
					$anchor = id
					$rev_mid = $rev_mid.append(mchild)
				}
				_ => {}
			}
		}
		$idx_i = $idx_i - 1
	}

	($prefix.concat(reverse_mounted($rev_mid)).concat(suffix), $cur)
}

## O(n log n) patience-sorting LIS mask: returns a Bool per slot indicating whether
## that matched index belongs to the longest strictly increasing subsequence of `source`
## (ignoring zeros, which represent newly mounted nodes).
lis_mask : List(U64) -> List(Bool)
lis_mask = |source| {
	n = source.len()
	empty_tails : List(U64)
	empty_tails = []
	var $tails = empty_tails
	var $preds = List.repeat(n, n)
	var $k = 0.U64
	while $k < n {
		val = source.get($k) ?? 0
		if val > 0 {
			# Binary search first tail index whose source value >= val.
			var $lo = 0.U64
			var $hi = $tails.len()
			while $lo < $hi {
				mid = $lo + ($hi - $lo) // 2
				tail_pos = $tails.get(mid) ?? 0
				tail_val = source.get(tail_pos) ?? 0
				if tail_val < val {
					$lo = mid + 1
				} else {
					$hi = mid
				}
			}
			if $lo > 0 {
				$preds = set_u64($preds, $k, $tails.get($lo - 1) ?? n)
			}
			if $lo == $tails.len() {
				$tails = $tails.append($k)
			} else {
				$tails = set_u64($tails, $lo, $k)
			}
		}
		$k = $k + 1
	}
	var $mask = List.repeat(Bool.False, n)
	if !$tails.is_empty() {
		var $cur_pos = $tails.last() ?? n
		while $cur_pos < n {
			$mask = set_bool($mask, $cur_pos, Bool.True)
			next_pos = $preds.get($cur_pos) ?? n
			$cur_pos = next_pos
		}
	}
	$mask
}

can_match_keyed : Mounted, TeaRuntime.VNode(msg) -> Bool
can_match_keyed = |m, v| match (mounted_key(m), vnode_key(v)) {
	(Key(ok), Key(nk)) => ok == nk and same_node_kind(m, v)
	_ => Bool.False
}

find_unclaimed_by_key : Dict(Str, List(U64)), List(Bool), List(TeaRuntime.VNode(msg)), U64, Mounted, Str -> Try(U64, [NotFound])
find_unclaimed_by_key = |key_to_positions, claimed, new_children, start, old_c, k| {
	positions = key_to_positions.get(k) ?? []
	var $i = 0.U64
	while $i < positions.len() {
		pos = positions.get($i) ?? 0
		if !(claimed.get(pos) ?? Bool.True) {
			match new_children.get(start + pos) {
				Ok(new_c) if same_node_kind(old_c, new_c) => return Ok(pos)
				_ => {}
			}
		}
		$i = $i + 1
	}
	Err(NotFound)
}

find_unclaimed_unkeyed : List(Bool), List(TeaRuntime.VNode(msg)), U64, U64, Mounted -> Try(U64, [NotFound])
find_unclaimed_unkeyed = |claimed, new_children, start, mid_len, old_c| {
	var $i = 0.U64
	while $i < mid_len {
		if !(claimed.get($i) ?? Bool.True) {
			match new_children.get(start + $i) {
				Ok(new_c) if vnode_key(new_c) == NoKey and same_node_kind(old_c, new_c) => return Ok($i)
				_ => {}
			}
		}
		$i = $i + 1
	}
	Err(NotFound)
}

reverse_mounted : List(Mounted) -> List(Mounted)
reverse_mounted = |items| {
	var $out = List.with_capacity(items.len())
	var $i = items.len().to_i64_wrap() - 1
	while $i >= 0 {
		match items.get($i.to_u64_wrap()) {
			Ok(item) => {
				$out = $out.append(item)
			}
			_ => {}
		}
		$i = $i - 1
	}
	$out
}

set_bool : List(Bool), U64, Bool -> List(Bool)
set_bool = |items, idx, val| match items.set(idx, val) {
	Ok(next) => next
	Err(OutOfBounds) => crash "internal: diff_children_keyed bool index out of bounds"
}

set_u64 : List(U64), U64, U64 -> List(U64)
set_u64 = |items, idx, val| match items.set(idx, val) {
	Ok(next) => next
	Err(OutOfBounds) => crash "internal: diff_children_keyed u64 index out of bounds"
}

has_any_key_mounted : List(Mounted) -> Bool
has_any_key_mounted = |items| {
	var $i = 0.U64
	while $i < items.len() {
		match items.get($i) {
			Ok(m) if mounted_key(m) != NoKey => return Bool.True
			_ => {}
		}
		$i = $i + 1
	}
	Bool.False
}

has_any_key_vnode : List(TeaRuntime.VNode(msg)) -> Bool
has_any_key_vnode = |items| {
	var $i = 0.U64
	while $i < items.len() {
		match items.get($i) {
			Ok(v) if vnode_key(v) != NoKey => return Bool.True
			_ => {}
		}
		$i = $i + 1
	}
	Bool.False
}

# --- Commands, Subscriptions & Ref resolution ---

run_cmds : TeaRuntime.ProgramSpec(model, msg), CheckedProps, List(Str), model, Encoder, Dict(Str, U32), U64, List(PendingFx(msg)), List(TeaRuntime.Cmd(msg)) -> (model, Encoder, U64, List(PendingFx(msg)), Bool)
run_cmds = |spec, checked, worker_names, start_model, start_enc, focus_map, start_req, start_pending, cmds| {
	var $model = start_model
	var $enc = start_enc
	var $req = start_req
	var $pending = start_pending
	var $changed = Bool.False
	# Process commands in strict left-to-right DFS order using a LIFO stack.
	var $stack = push_cmds_reversed([], cmds)
	while !$stack.is_empty() {
		top_idx = $stack.len() - 1
		current = $stack.get(top_idx)
		$stack = $stack.take_first(top_idx)
		match current {
			Ok(TeaRuntime.Cmd.None) => {}
			Ok(TeaRuntime.Cmd.Batch(items)) => {
				$stack = push_cmds_reversed($stack, items)
			}
			Ok(TeaRuntime.Cmd.Cancel(key)) => {
				(e1, p1) = cancel_by_key($enc, $pending, key)
				$enc = e1
				$pending = p1
			}
			Ok(TeaRuntime.Cmd.Exec(eff_cmd)) => {
				$enc = emit_effect_command($enc, checked.media, worker_names, focus_map, eff_cmd)
			}
			Ok(TeaRuntime.Cmd.Send(send_req)) => {
				# Latest cancels any previous live request sharing the same key.
				match send_req.key {
					Key(k) => {
						(e0, p0) = cancel_by_key($enc, $pending, k)
						$enc = e0
						$pending = p0
					}
					NoKey => {}
				}
				match send_req.local_again {
					RunAgain(run) => match run() {
						Ok(msg) => {
							(next_m, next_cmd) = (spec.update)($model, msg)
							$model = next_m
							$changed = Bool.True
							$stack = $stack.append(next_cmd)
						}
						Err(Ignore) => {}
					}
					NoAgain => match send_req.data.local_refusal {
						Refused(refusal_bytes) => match (send_req.on_result)(LocalRefused(refusal_bytes)) {
							Ok(msg) => {
								(next_m, next_cmd) = (spec.update)($model, msg)
								$model = next_m
								$changed = Bool.True
								$stack = $stack.append(next_cmd)
							}
							Err(Ignore) => {}
						}
						None => {
							check_service(checked.media, worker_names, send_req.data.kind, send_req.data.payload)
							req_id = $req
							$req = req_id + 1
							handle_tokens = send_req.data.handles.map(|h| h.token())
							$enc = emit_service_fx($enc, req_id, send_req.data.kind, send_req.progress_ms, handle_tokens, send_req.data.payload)
							$pending = $pending.append({
								req_id,
								latest_key: send_req.key,
								delivery: send_req.data.policy.delivery,
								on_progress: send_req.on_progress,
								on_result: send_req.on_result,
							})
						}
					}
				}
			}
			Err(_) => {}
		}
	}
	($model, $enc, $req, $pending, $changed)
}

push_cmds_reversed : List(TeaRuntime.Cmd(msg)), List(TeaRuntime.Cmd(msg)) -> List(TeaRuntime.Cmd(msg))
push_cmds_reversed = |stack, items| {
	var $out = stack
	var $i = items.len().to_i64_wrap() - 1
	while $i >= 0 {
		match items.get($i.to_u64_wrap()) {
			Ok(cmd) => {
				$out = $out.append(cmd)
			}
			Err(_) => {}
		}
		$i = $i - 1
	}
	$out
}

cancel_by_key : Encoder, List(PendingFx(msg)), Str -> (Encoder, List(PendingFx(msg)))
cancel_by_key = |enc, pending, target_key| {
	var $enc = enc
	var $kept = List.with_capacity(pending.len())
	for entry in pending {
		match entry.latest_key {
			Key(k) if k == target_key => {
				$enc = emit_cancel($enc, entry.req_id)
			}
			_ => {
				$kept = $kept.append(entry)
			}
		}
	}
	($enc, $kept)
}

emit_effect_command : Encoder, List(Str), List(Str), Dict(Str, U32), Effect.Command -> Encoder
emit_effect_command = |enc, media, worker_names, focus_map, cmd| match cmd {
	ServiceCommand(sc) => {
		data = sc.data()
		check_service(media, worker_names, data.kind, data.payload)
		emit_service_cmd(enc, data.kind, data.handles.map(|h| h.token()), data.payload)
	}
	ViewTransition(names) => emit_transition(enc, names)
	Focus(name) => emit_named_ref(enc, focus_map, 1, name)
	Blur(name) => emit_named_ref(enc, focus_map, 2, name)
	SelectText(name) => emit_named_ref(enc, focus_map, 3, name)
	ApplyValue(name) => emit_named_ref(enc, focus_map, 4, name)
	FocusInPlace(name) => emit_named_ref(enc, focus_map, 5, name)
	ScrollIntoView(name, props) => match focus_map.get(name) {
		Ok(node_id) => emit_scroll_into_view(enc, node_id, props)
		Err(KeyNotFound) => enc
	}
	ScrollTo(name, props) => match focus_map.get(name) {
		Ok(node_id) => emit_scroll_to(enc, node_id, props)
		Err(KeyNotFound) => enc
	}
}

emit_named_ref : Encoder, Dict(Str, U32), U8, Str -> Encoder
emit_named_ref = |enc, focus_map, op, name| match focus_map.get(name) {
	Ok(node_id) => emit_ref(enc, op, node_id)
	Err(KeyNotFound) => enc
}

flatten_subs : TeaRuntime.Sub(msg) -> (List(SubReq(msg)), Bool)
flatten_subs = |root| {
	var $reqs = []
	var $guard = Bool.False
	var $stack = [root]
	var $idx = 0.U64
	while $idx < $stack.len() {
		match $stack.get($idx) {
			Ok(TeaRuntime.Sub.NoSub) => {}
			Ok(TeaRuntime.Sub.GuardLeave(on)) => {
				if on {
					$guard = Bool.True
				}
			}
			Ok(TeaRuntime.Sub.Subs(items)) => {
				$stack = $stack.concat(items)
			}
			Ok(TeaRuntime.Sub.Listen(req)) => {
				$reqs = $reqs.append(req)
			}
			Err(_) => {}
		}
		$idx = $idx + 1
	}
	($reqs, $guard)
}

reconcile_subs : CheckedProps, List(Str), Encoder, U64, List(ActiveSub(msg)), Bool, TeaRuntime.Sub(msg) -> (Encoder, U64, List(ActiveSub(msg)), Bool, List(msg))
reconcile_subs = |checked, worker_names, enc, next_req, old_subs, old_guard, sub_tree| {
	(new_subs, new_guard) = flatten_subs(sub_tree)
	var $enc = if (old_guard == new_guard) enc else emit_guard(enc, new_guard)
	if old_subs.is_empty() and new_subs.is_empty() {
		return ($enc, next_req, [], new_guard, [])
	}
	var $req = next_req
	var $next_active = List.with_capacity(new_subs.len())
	var $immediate_msgs = []
	for old in old_subs {
		match find_sub_req(new_subs, old.key) {
			Ok(ns) if ns.data.kind == old.kind and ns.data.payload == old.payload and ns.data.handles.map(|h| h.token()) == old.handles => {}
			_ => {
				$enc = emit_cancel($enc, old.req_id)
			}
		}
	}
	for ns in new_subs {
		handles = ns.data.handles.map(|h| h.token())
		match find_active_sub_by_key(old_subs, ns.key) {
			Ok(old) if ns.data.kind == old.kind and ns.data.payload == old.payload and handles == old.handles => {
				$next_active = $next_active.append({ ..old, on_result: ns.on_result })
			}
			_ => match ns.local_again {
				RunAgain(run) => match run() {
					Ok(m) => {
						$immediate_msgs = $immediate_msgs.append(m)
					}
					Err(Ignore) => {}
				}
				NoAgain => match ns.data.local_refusal {
					Refused(bytes) => match (ns.on_result)(LocalRefused(bytes)) {
						Ok(m) => {
							$immediate_msgs = $immediate_msgs.append(m)
						}
						Err(Ignore) => {}
					}
					None => {
						check_service(checked.media, worker_names, ns.data.kind, ns.data.payload)
						req_id = $req
						$req = req_id + 1
						$enc = emit_service_fx($enc, req_id, ns.data.kind, 0, handles, ns.data.payload)
						$next_active = $next_active.append({ key: ns.key, req_id, kind: ns.data.kind, handles, payload: ns.data.payload, on_result: ns.on_result })
					}
				}
			}
		}
	}
	($enc, $req, $next_active, new_guard, $immediate_msgs)
}

find_sub_req : List(SubReq(msg)), Str -> Try(SubReq(msg), [NotFound])
find_sub_req = |subs, key| {
	var $i = 0.U64
	while $i < subs.len() {
		match subs.get($i) {
			Ok(s) if s.key == key => return Ok(s)
			_ => {}
		}
		$i = $i + 1
	}
	Err(NotFound)
}

find_active_sub_by_key : List(ActiveSub(msg)), Str -> Try(ActiveSub(msg), [NotFound])
find_active_sub_by_key = |subs, key| {
	var $i = 0.U64
	while $i < subs.len() {
		match subs.get($i) {
			Ok(s) if s.key == key => return Ok(s)
			_ => {}
		}
		$i = $i + 1
	}
	Err(NotFound)
}

take_pending_fx : List(PendingFx(msg)), U64, Bool -> [Found(PendingFx(msg), List(PendingFx(msg))), Missing]
take_pending_fx = |pending, req_id, is_last| {
	var $i = 0.U64
	while $i < pending.len() {
		match pending.get($i) {
			Ok(entry) if entry.req_id == req_id => {
				rest = if is_last {
					pending.take_first($i).concat(pending.drop_first($i + 1))
				} else {
					pending
				}
				return Found(entry, rest)
			}
			_ => {}
		}
		$i = $i + 1
	}
	Missing
}

take_active_sub : List(ActiveSub(msg)), U64, Bool -> [Found(ActiveSub(msg), List(ActiveSub(msg))), Missing]
take_active_sub = |subs, req_id, is_last| {
	var $i = 0.U64
	while $i < subs.len() {
		match subs.get($i) {
			Ok(entry) if entry.req_id == req_id => {
				rest = if is_last {
					subs.take_first($i).concat(subs.drop_first($i + 1))
				} else {
					subs
				}
				return Found(entry, rest)
			}
			_ => {}
		}
		$i = $i + 1
	}
	Missing
}

# --- Inbound payload decoders (mirroring roc-signals Core.roc byte-for-byte) ---

parse_service_answer : List(U8), List(Box(U64)) -> Try((Bool, EngineHost.ServiceFrame), [MalformedAnswer])
parse_service_answer = |record, boxes| {
	if record.len() < 12 {
		return Err(MalformedAnswer)
	}
	ended = (record.get(1) ?? 1) != 0
	tag_lo = (record.get(2) ?? 0).to_u16()
	tag_hi = (record.get(3) ?? 0).to_u16().shl_wrap(8)
	body_len = (ServiceWire.get_u32(record, 8) ? |_| MalformedAnswer).to_u64()
	if 12 + body_len > record.len() {
		return Err(MalformedAnswer)
	}
	Ok((
		ended,
		{
			tag: tag_lo + tag_hi,
			payload: record.sublist({ start: 12, len: body_len }),
			handles: boxes.map(EngineHost.handle_from_box),
		},
	))
}

decode_transfer_progress : EngineHost.ServiceFrame -> Try(TeaRuntime.ProgressInfo, [NotProgress])
decode_transfer_progress = |{ tag, payload, handles }| {
	if tag != 26 or !handles.is_empty() or payload.len() != 18 {
		return Err(NotProgress)
	}
	dir = payload.get(0) ?? 0
	if dir != 1 and dir != 2 {
		return Err(NotProgress)
	}
	done = ServiceWire.get_u64(payload, 1) ? |_| NotProgress
	total_bytes = ServiceWire.get_u64(payload, 10) ? |_| NotProgress
	total = match payload.get(9) {
		Ok(0) if total_bytes == 0 => Unknown
		Ok(1) => Known(total_bytes)
		_ => return Err(NotProgress)
	}
	Ok({ done, total })
}

decode_event_payload : TeaRuntime.Handler(msg), List(U8) -> Try(msg, [Ignore])
decode_event_payload = |handler, bytes| match handler {
	Tap(msg) => Ok(msg)
	Click(f) => Ok(f(read_click(bytes) ?? crash "contract: malformed click event payload"))
	Text(f) => Ok(f(Str.from_utf8(bytes) ?? crash "contract: text event payload is not UTF-8"))
	Bool(f) => match bytes {
		[0] => Ok(f(Bool.False))
		[1] => Ok(f(Bool.True))
		_ => crash "contract: malformed boolean event payload"
	}
	Key(f) => Ok(f(read_key(bytes) ?? crash "contract: malformed key event payload"))
	Size(f) => Ok(f(read_size(bytes) ?? crash "contract: malformed size event payload"))
	Pointer(f) => Ok(f(read_pointer(bytes) ?? crash "contract: malformed pointer event payload"))
	Gesture(f) => {
		word = Str.from_utf8(bytes) ?? crash "contract: gesture event payload is not UTF-8"
		Ok(f(ListWords.parse_gesture(word) ?? crash "contract: malformed gesture event payload: ${word}"))
	}
	PageGesture(f) => {
		word = Str.from_utf8(bytes) ?? crash "contract: page gesture event payload is not UTF-8"
		Ok(f(ListWords.parse_page_gesture(word) ?? crash "contract: malformed page gesture event payload: ${word}"))
	}
	Files(_) | DragOut(_) => crash "contract: handle event arrived through non-handle entry point"
}

decode_handles_payload : TeaRuntime.Handler(msg), List(U8), List(Box(U64)) -> Try(msg, [Ignore])
decode_handles_payload = |handler, record, blobs| {
	handles = blobs.map(EngineHost.handle_from_box)
	match handler {
		Files(f) => match GivenInternal.decode(record, handles) {
			Ok(received) => Ok(f(received))
			Err(err) => crash "contract: malformed files event payload: ${FileInternal.format_wire_error(err)}"
		}
		DragOut(f) => match FileInternal.decode_drag_out(record, handles) {
			Ok(drag) => Ok(f(drag))
			Err(reason) => crash "contract: malformed drag-out event payload: ${reason}"
		}
		_ => decode_event_payload(handler, record)
	}
}

read_click : List(U8) -> Try(Look.Click, [InvalidClick])
read_click = |bytes| {
	flags = bytes.first() ? |_| InvalidClick
	if flags > 15 {
		return Err(InvalidClick)
	}
	link = match bytes.get(1) ? |_| InvalidClick {
		0 if bytes.len() == 2 => NoLink
		1 => {
			(href, after_href) = ServiceWire.get_str(bytes, 2) ? |_| InvalidClick
			(target, after_target) = ServiceWire.get_str(bytes, after_href) ? |_| InvalidClick
			download = bytes.get(after_target) ? |_| InvalidClick
			if download > 1 or after_target + 1 != bytes.len() {
				return Err(InvalidClick)
			}
			Link({ href, target, download: download == 1 })
		}
		_ => return Err(InvalidClick)
	}
	Ok({
		ctrl: flags.bitwise_and(1) != 0,
		alt: flags.bitwise_and(2) != 0,
		shift: flags.bitwise_and(4) != 0,
		meta: flags.bitwise_and(8) != 0,
		link,
	})
}

read_key : List(U8) -> Try(Look.Key, [InvalidKey])
read_key = |bytes| {
	flags = bytes.first() ? |_| InvalidKey
	if flags.bitwise_and(192) != 0 {
		return Err(InvalidKey)
	}
	(key, next) = ServiceWire.get_str(bytes, 1) ? |_| InvalidKey
	if key.is_empty() {
		return Err(InvalidKey)
	}
	(code, after) = ServiceWire.get_str(bytes, next) ? |_| InvalidKey
	heard = bytes.get(after) ? |_| InvalidKey
	if heard.bitwise_and(224) != 0 {
		return Err(InvalidKey)
	}
	(heard_key, end) = ServiceWire.get_str(bytes, after + 1) ? |_| InvalidKey
	if heard_key.is_empty() or end != bytes.len() {
		return Err(InvalidKey)
	}
	var $chord = Look.Chord.plain(heard_key)
	if heard.bitwise_and(1) != 0 {
		$chord = $chord.with_ctrl()
	}
	if heard.bitwise_and(2) != 0 {
		$chord = $chord.with_alt()
	}
	if heard.bitwise_and(4) != 0 {
		$chord = $chord.with_shift()
	}
	if heard.bitwise_and(8) != 0 {
		$chord = $chord.with_meta()
	}
	if heard.bitwise_and(16) != 0 {
		$chord = $chord.primary()
	}
	Ok({
		key,
		code,
		ctrl: flags.bitwise_and(1) != 0,
		alt: flags.bitwise_and(2) != 0,
		shift: flags.bitwise_and(4) != 0,
		meta: flags.bitwise_and(8) != 0,
		repeat: flags.bitwise_and(16) != 0,
		composing: flags.bitwise_and(32) != 0,
		heard: $chord,
	})
}

read_size : List(U8) -> Try(Layout.Size, [InvalidSize])
read_size = |bytes| {
	if bytes.len() != 8 {
		return Err(InvalidSize)
	}
	width = ServiceWire.get_u32(bytes, 0) ? |_| InvalidSize
	height = ServiceWire.get_u32(bytes, 4) ? |_| InvalidSize
	Ok({ width, height })
}

read_pointer : List(U8) -> Try(Look.Pointer, [InvalidPointer])
read_pointer = |bytes| match bytes {
	[a, b, c, d, kind_byte, button_byte, buttons_low, buttons_high, mods, primary_byte, at_byte, .. as rest] => {
		id = a.to_u32() + b.to_u32().shl_wrap(8) + c.to_u32().shl_wrap(16) + d.to_u32().shl_wrap(24)
		kind = match kind_byte {
			0 => Mouse
			1 => Pen
			2 => Touch
			3 => Other
			_ => return Err(InvalidPointer)
		}
		button = match button_byte {
			0 => None
			1 => Main
			2 => Middle
			3 => Secondary
			4 => Back
			5 => Forward
			encoded => Other(encoded - 1)
		}
		if mods > 15 or primary_byte > 1 {
			return Err(InvalidPointer)
		}
		at = match (at_byte, rest) {
			(0, []) => Outside
			(1, [x_low, x_high, y_low, y_high, .. as text]) => {
				x = x_low.to_u16() + x_high.to_u16().shl_wrap(8)
				y = y_low.to_u16() + y_high.to_u16().shl_wrap(8)
				if x > 10000 or y > 10000 {
					return Err(InvalidPointer)
				}
				(zone, end) = ServiceWire.get_str(text, 0) ? |_| InvalidPointer
				if zone.is_empty() or end != text.len() {
					return Err(InvalidPointer)
				}
				In({ zone, x, y })
			}
			_ => return Err(InvalidPointer)
		}
		Ok({
			id,
			kind,
			button,
			buttons: buttons_low.to_u16() + buttons_high.to_u16().shl_wrap(8),
			modifiers: {
				shift: mods.bitwise_and(1) != 0,
				ctrl: mods.bitwise_and(2) != 0,
				alt: mods.bitwise_and(4) != 0,
				meta: mods.bitwise_and(8) != 0,
			},
			primary: primary_byte == 1,
			at,
		})
	}
	_ => Err(InvalidPointer)
}

# --- Protocol 28 binary wire encoding ---

ensure_started : List(U8) -> List(U8)
ensure_started = |bytes| if (bytes.is_empty()) List.with_capacity(128).append(0) else bytes

merge_batches : List(U8), List(U8) -> List(U8)
merge_batches = |a, b| {
	if a.is_empty() {
		return b
	}
	if b.is_empty() {
		return a
	}
	flag_a = a.first() ?? 0
	flag_b = b.first() ?? 0
	merged = set_u8(a, 0, flag_a.bitwise_or(flag_b))
	merged.concat(b.drop_first(1))
}

put_u16 : List(U8), U16 -> List(U8)
put_u16 = |bytes, value| bytes.append(value.to_u8_wrap()).append(value.shr_zf_wrap(8).to_u8_wrap())

put_expanded_name : List(U8), Str -> List(U8)
put_expanded_name = |bytes, local|
	ServiceWire.put_str(bytes.append(0).append(0).append(0).append(0).append(0), local)

put_decl_section : List(U8), U8, List(U8) -> List(U8)
put_decl_section = |bytes, tag, body|
	ServiceWire.put_u32(bytes.append(tag), body.len().to_u32_wrap()).concat(body)

encode_str_list : List(Str) -> List(U8)
encode_str_list = |items|
	items.fold(ServiceWire.put_u32([], items.len().to_u32_wrap()), ServiceWire.put_str)

put_service_envelope : List(U8), List(U64), List(U8) -> List(U8)
put_service_envelope = |bytes, handles, body| {
	with_handles = handles.fold(ServiceWire.put_u32(bytes, handles.len().to_u32_wrap()), ServiceWire.put_u64)
	ServiceWire.put_u32(with_handles, body.len().to_u32_wrap()).concat(body)
}

emit_elem : Encoder, U32, U32, U32, Str -> Encoder
emit_elem = |{ bytes, counters }, id, parent, before, tag| {
	b = ensure_started(bytes)
		.append(8)
		|> ServiceWire.put_u32(id)
		|> ServiceWire.put_u32(parent)
		|> ServiceWire.put_u32(before)
		|> put_expanded_name(tag)
		.append(0)
	{ bytes: b, counters: { ..counters, elems: counters.elems + 1 } }
}

emit_attr_set : Encoder, U32, Str, Str -> Encoder
emit_attr_set = |{ bytes, counters }, id, name, value| {
	b = ensure_started(bytes)
		.append(9)
		|> ServiceWire.put_u32(id)
		|> put_expanded_name(name)
		.append(1)
		|> ServiceWire.put_str(value)
	{ bytes: b, counters: { ..counters, attrs: counters.attrs + 1 } }
}

emit_attr_remove : Encoder, U32, Str -> Encoder
emit_attr_remove = |{ bytes, counters }, id, name| {
	b = ensure_started(bytes)
		.append(9)
		|> ServiceWire.put_u32(id)
		|> put_expanded_name(name)
		.append(0)
	{ bytes: b, counters: { ..counters, attrs: counters.attrs + 1 } }
}

emit_textnode : Encoder, U32, U32, U32, Str -> Encoder
emit_textnode = |{ bytes, counters }, id, parent, before, text| {
	b = ensure_started(bytes)
		.append(10)
		|> ServiceWire.put_u32(id)
		|> ServiceWire.put_u32(parent)
		|> ServiceWire.put_u32(before)
		|> ServiceWire.put_str(text)
	{ bytes: b, counters: { ..counters, textnodes: counters.textnodes + 1 } }
}

emit_comment : Encoder, U32, U32, U32 -> Encoder
emit_comment = |{ bytes, counters }, id, parent, before| {
	b = ensure_started(bytes)
		.append(26)
		|> ServiceWire.put_u32(id)
		|> ServiceWire.put_u32(parent)
		|> ServiceWire.put_u32(before)
		|> ServiceWire.put_str("")
	{ bytes: b, counters: { ..counters, comments: counters.comments + 1 } }
}

emit_listen : Encoder, U32, U32, Str, U8, U32 -> Encoder
emit_listen = |{ bytes, counters }, id, handler_id, event_type, kind, policies| {
	b = ensure_started(bytes)
		.append(11)
		|> ServiceWire.put_u32(id)
		|> ServiceWire.put_u32(handler_id)
		|> ServiceWire.put_str(event_type)
		.append(kind)
		|> ServiceWire.put_u32(policies)
	{ bytes: b, counters: { ..counters, listens: counters.listens + 1 } }
}

emit_unlisten : Encoder, U32, Str -> Encoder
emit_unlisten = |{ bytes, counters }, id, event_type| {
	b = ensure_started(bytes)
		.append(38)
		|> ServiceWire.put_u32(id)
		|> ServiceWire.put_str(event_type)
	{ bytes: b, counters }
}

emit_settext : Encoder, U32, Str -> Encoder
emit_settext = |{ bytes, counters }, id, text| {
	b = ensure_started(bytes)
		.append(12)
		|> ServiceWire.put_u32(id)
		|> ServiceWire.put_str(text)
	{ bytes: b, counters: { ..counters, settexts: counters.settexts + 1 } }
}

emit_remove : Encoder, U32 -> Encoder
emit_remove = |{ bytes, counters }, id| {
	b = ensure_started(bytes).append(5) |> ServiceWire.put_u32(id)
	{ bytes: b, counters: { ..counters, removes: counters.removes + 1 } }
}

emit_move : Encoder, U32, U32 -> Encoder
emit_move = |{ bytes, counters }, id, before| {
	b = ensure_started(bytes).append(4) |> ServiceWire.put_u32(id) |> ServiceWire.put_u32(before)
	{ bytes: b, counters: { ..counters, moves: counters.moves + 1 } }
}

emit_prop : Encoder, U32, U8, Str -> Encoder
emit_prop = |{ bytes, counters }, id, prop_id, value| {
	b = ensure_started(bytes)
		.append(21)
		|> ServiceWire.put_u32(id)
		.append(prop_id)
		|> ServiceWire.put_str(value)
	{ bytes: b, counters: { ..counters, props: counters.props + 1 } }
}

emit_cancel : Encoder, U64 -> Encoder
emit_cancel = |{ bytes, counters }, req_id| {
	b = ensure_started(bytes).append(14) |> ServiceWire.put_u64(req_id)
	{ bytes: b, counters: { ..counters, fx_cancelled: counters.fx_cancelled + 1 } }
}

emit_ref : Encoder, U8, U32 -> Encoder
emit_ref = |{ bytes, counters }, op, node_id| {
	b = ensure_started(bytes).append(18).append(op) |> ServiceWire.put_u32(node_id)
	{ bytes: b, counters }
}

emit_scroll_into_view : Encoder, U32, { block : Effect.Align, inline : Effect.Align, behavior : Effect.ScrollBehavior } -> Encoder
emit_scroll_into_view = |{ bytes, counters }, node_id, props| {
	b = ensure_started(bytes)
		.append(18)
		.append(6)
		|> ServiceWire.put_u32(node_id)
		.append(align_byte(props.block))
		.append(align_byte(props.inline))
		.append(behavior_byte(props.behavior))
	{ bytes: b, counters }
}

emit_scroll_to : Encoder, U32, { top : Effect.Edge, left : Effect.Edge, behavior : Effect.ScrollBehavior } -> Encoder
emit_scroll_to = |{ bytes, counters }, node_id, props| {
	head = ensure_started(bytes).append(18).append(7) |> ServiceWire.put_u32(node_id)
	b = put_edge(put_edge(head, props.top), props.left).append(behavior_byte(props.behavior))
	{ bytes: b, counters }
}

align_byte : Effect.Align -> U8
align_byte = |alignment| match alignment {
	Start => 0
	Center => 1
	End => 2
	Nearest => 3
}

behavior_byte : Effect.ScrollBehavior -> U8
behavior_byte = |behavior| match behavior {
	Auto => 0
	Instant => 1
	Smooth => 2
}

put_edge : List(U8), Effect.Edge -> List(U8)
put_edge = |bytes, edge| match edge {
	Keep => bytes.append(0)
	Start => bytes.append(1)
	End => bytes.append(2)
	Px(offset) => ServiceWire.put_u32(bytes.append(3), offset)
}

emit_transition : Encoder, List(Str) -> Encoder
emit_transition = |{ bytes, counters }, names| {
	b = names.fold(ServiceWire.put_u32(ensure_started(bytes).append(24), names.len().to_u32_wrap()), ServiceWire.put_str)
	{ bytes: b, counters }
}

emit_guard : Encoder, Bool -> Encoder
emit_guard = |{ bytes, counters }, on| {
	b = ensure_started(bytes).append(25).append(if (on) 1 else 0)
	{ bytes: b, counters: { ..counters, guards: counters.guards + 1 } }
}

emit_service_fx : Encoder, U64, U16, U32, List(U64), List(U8) -> Encoder
emit_service_fx = |{ bytes, counters }, req_id, kind, progress_ms, handles, body| {
	b = ensure_started(bytes)
		.append(32)
		|> ServiceWire.put_u64(req_id)
		|> put_u16(kind)
		|> ServiceWire.put_u32(progress_ms)
		|> put_service_envelope(handles, body)
	{ bytes: b, counters: { ..counters, fx_issued: counters.fx_issued + 1 } }
}

emit_service_cmd : Encoder, U16, List(U64), List(U8) -> Encoder
emit_service_cmd = |{ bytes, counters }, kind, handles, body| {
	b = ensure_started(bytes)
		.append(33)
		|> put_u16(kind)
		|> put_service_envelope(handles, body)
	{ bytes: b, counters: { ..counters, service_cmds: counters.service_cmds + 1 } }
}

# --- Work record (59 counters, 476 bytes, mutated in place on host reuse) ---

work_counter_count : U64
work_counter_count = 59

work_buf_len : U64
work_buf_len = 4 + work_counter_count * 8

init_work_buf : () -> List(U8)
init_work_buf = || set_u8(List.repeat(0.U8, work_buf_len), 0, work_counter_count.to_u8_wrap())

write_work_record : List(U8), Counters -> List(U8)
write_work_record = |wbuf, c| {
	buf = if (wbuf.len() >= work_buf_len) wbuf else init_work_buf()
	buf
		|> set_counter(4, c.moves)
		|> set_counter(5, c.removes)
		|> set_counter(8, c.elems)
		|> set_counter(9, c.attrs)
		|> set_counter(10, c.textnodes)
		|> set_counter(11, c.listens)
		|> set_counter(12, c.settexts)
		|> set_counter(30, c.turns)
		|> set_counter(32, c.fx_issued)
		|> set_counter(33, c.fx_delivered)
		|> set_counter(36, c.fx_cancelled)
		|> set_counter(40, c.service_cmds)
		|> set_counter(42, c.props)
		|> set_counter(46, c.guards)
		|> set_counter(47, c.fx_progress)
		|> set_counter(48, c.comments)
}

set_u8 : List(U8), U64, U8 -> List(U8)
set_u8 = |buf, at, byte| match buf.set(at, byte) {
	Ok(next) => next
	Err(OutOfBounds) => crash "internal: work buffer index out of bounds"
}

set_counter : List(U8), U64, U64 -> List(U8)
set_counter = |buf, index, value| {
	at = 4 + 8 * index
	buf
		|> set_u8(at, value.to_u8_wrap())
		|> set_u8(at + 1, value.shr_zf_wrap(8).to_u8_wrap())
		|> set_u8(at + 2, value.shr_zf_wrap(16).to_u8_wrap())
		|> set_u8(at + 3, value.shr_zf_wrap(24).to_u8_wrap())
		|> set_u8(at + 4, value.shr_zf_wrap(32).to_u8_wrap())
		|> set_u8(at + 5, value.shr_zf_wrap(40).to_u8_wrap())
		|> set_u8(at + 6, value.shr_zf_wrap(48).to_u8_wrap())
		|> set_u8(at + 7, value.shr_zf_wrap(56).to_u8_wrap())
}

# --- Unit tests ---

## Helper to build a full element VNode concisely in tests.
t_elem = |tag, key, attrs, props, listeners, focus_name, children|
	TeaRuntime.elem({ tag, key, attrs, props, listeners, focus_name, children })

## Helper to count occurrences of an opcode in a simple batch (for unit assertions).
has_opcode_bytes : List(U8), List(U8) -> Bool
has_opcode_bytes = |haystack, needle| {
	if needle.is_empty() or needle.len() > haystack.len() {
		return Bool.False
	}
	var $i = 0.U64
	while $i + needle.len() <= haystack.len() {
		if haystack.sublist({ start: $i, len: needle.len() }) == needle {
			return Bool.True
		}
		$i = $i + 1
	}
	Bool.False
}

## Declarations emit exact sections [2, 6, 10, 11, 12, 14] in host order.
expect {
	bytes = TeaRuntime.encode_declarations({ storage_keys: ["k"], media: ["(color)"], zone_days: 7, session_keys: ["s"], env_vars: ["E"] })
	var $at = 0.U64
	var $tags = []
	while $at < bytes.len() {
		tag = bytes.get($at) ?? 255
		len = (ServiceWire.get_u32(bytes, $at + 1) ?? 0).to_u64()
		$tags = $tags.append(tag)
		$at = $at + 5 + len
	}
	$tags == [2, 6, 10, 11, 12, 14] and $at == bytes.len()
}

## Unkeyed diffing, attr/prop add+change+clear, stable LISTEN swap (0 bytes), and UNLISTEN (opcode 38).
expect {
	prog = TeaRuntime.program({
		props: {},
		init: |_| (0.U64, TeaRuntime.none()),
		update: |n, msg| match msg {
			Bump => (n + 1, TeaRuntime.none())
		},
		view: |n|
			t_elem(
				"ui-vstack",
				NoKey,
				[],
				[],
				[],
				Unnamed,
				[
					t_elem(
						"ui-status-text",
						NoKey,
						[{ name: "text", value: n.to_str() }],
						if (n < 2) [{ id: 1, value: n.to_str() }] else [],
						if (n == 0) [{ event: "hover", kind: 0, policies: 0, handler: Tap(Bump) }] else [],
						Unnamed,
						[],
					),
					t_elem(
						"ui-button",
						NoKey,
						if (n == 0) [{ name: "enabled", value: "false" }] else [],
						[],
						[{ event: "click", kind: 10, policies: 0, handler: Click(|_| Bump) }],
						Unnamed,
						[TeaRuntime.text("Bump")],
					),
				],
			),
		subscriptions: |_| TeaRuntime.no_sub(),
	})
	d = Program.driver(prog)
	(s0, b0, w0) = (d.init)([])
	# n: 0 -> 1: removes "hover" listener (UNLISTEN 38 on node 2), clears "enabled" attr, swaps "click" with 0 LISTENs!
	(s1, b1, w1) = (d.event)(s0, b0, w0, 3, 2, [0, 0])
	# n: 1 -> 2: removes prop 1 ("value"), emits ATTR presence 0 on node 2!
	(s2, b2, w2) = (d.event)(s1, b1, w1, 3, 2, [0, 0])
	# Removed "hover" listener must no longer fire!
	(s3, b3, _w3) = (d.event)(s2, b2, w2, 2, 1, [])
	unlisten_hover = ServiceWire.put_str(ServiceWire.put_u32([38], 2), "hover")
	s0.counters.elems == 3
		and s0.counters.listens == 2
		and has_opcode_bytes(b1, unlisten_hover)
		and s1.counters.listens == 2
		and s2.counters.listens == 2
		and s2.model == 2
		and has_opcode_bytes(b2, ServiceWire.put_str([0, 0, 0, 0, 0], "value").append(0))
		and b3.is_empty()
		and s3.counters.turns == 3
}

## Keyed sibling diffing uses LIS for minimal MOVEs:
## [a, b, c] -> [c, a, b] emits ONLY 1 MOVE (c before a), NOT 2!
## [a, b, c] -> [a, x, b, c] hits prefix+suffix fast path: 1 ELEM, 0 MOVEs!
expect {
	prog = TeaRuntime.program({
		props: {},
		init: |_| (["a", "b", "c"], TeaRuntime.none()),
		update: |_, Set(xs)| (xs, TeaRuntime.none()),
		view: |xs|
			t_elem(
				"ui-vstack",
				NoKey,
				[],
				[],
				[
					{
						event: "set",
						kind: 1,
						policies: 0,
						handler: Text(|raw| Set(if (raw.is_empty()) [] else raw.split_on(","))),
					},
				],
				Unnamed,
				xs.map(|k| t_elem("ui-text", Key(k), [], [], [], Unnamed, [TeaRuntime.text(k)])),
			),
		subscriptions: |_| TeaRuntime.no_sub(),
	})
	d = Program.driver(prog)
	(s0, b0, w0) = (d.init)([])
	# Rotate [a, b, c] -> [c, a, b]: LIS is [a, b], so moves == 1!
	(s1, b1, w1) = (d.event)(s0, b0, w0, 1, 1, "c,a,b".to_utf8())
	# Insert x in middle [c, a, b] -> [c, x, a, b]: prefix c, suffix [a, b], 0 MOVEs!
	(s2, b2, w2) = (d.event)(s1, b1, w1, 1, 1, "c,x,a,b".to_utf8())
	# Remove a and b -> [c, x]: 2 removes, 0 MOVEs!
	(s3, _b3, _w3) = (d.event)(s2, b2, w2, 1, 1, "c,x".to_utf8())
	ids_of = |st| match st.mounted {
		MElem({ children, .. }) => children.map(mounted_id)
		_ => []
	}
	ids_of(s0) == [2, 4, 6]
		and ids_of(s1) == [6, 2, 4]
		and s1.counters.moves == 1
		and s1.counters.removes == 0
		and ids_of(s2) == [6, 8, 2, 4]
		and s2.counters.elems == s1.counters.elems + 1
		and s2.counters.moves == 1
		and ids_of(s3) == [6, 8]
		and s3.counters.removes == 2
		and s3.counters.moves == 1
}

## LIS handles general middle reorder [a, b, c, d, e] -> [a, d, b, c, e] with 1 MOVE.
expect {
	prog = TeaRuntime.program({
		props: {},
		init: |_| (["a", "b", "c", "d", "e"], TeaRuntime.none()),
		update: |_, Set(xs)| (xs, TeaRuntime.none()),
		view: |xs|
			t_elem(
				"ui-vstack",
				NoKey,
				[],
				[],
				[{ event: "set", kind: 1, policies: 0, handler: Text(|raw| Set(raw.split_on(","))) }],
				Unnamed,
				xs.map(|k| t_elem("ui-row", Key(k), [], [], [], Unnamed, [])),
			),
		subscriptions: |_| TeaRuntime.no_sub(),
	})
	d = Program.driver(prog)
	(s0, b0, w0) = (d.init)([])
	(s1, _b1, _w1) = (d.event)(s0, b0, w0, 1, 1, "a,d,b,c,e".to_utf8())
	ids_of = |st| match st.mounted {
		MElem({ children, .. }) => children.map(mounted_id)
		_ => []
	}
	ids_of(s0) == [2, 3, 4, 5, 6]
		and ids_of(s1) == [2, 5, 3, 4, 6]
		and s1.counters.moves == 1
		and s1.counters.removes == 0
}

## `lazy` skips calling the thunk when the key matches, emits 0 bytes, and preserves live handlers!
expect {
	prog = TeaRuntime.program({
		props: {},
		init: |_| ({ count: 0.U64, label: "v1" }, TeaRuntime.none()),
		update: |m, msg| match msg {
			Bump => ({ ..m, count: m.count + 1 }, TeaRuntime.none())
			Relabel(l) => ({ ..m, label: l }, TeaRuntime.none())
		},
		view: |m|
			t_elem(
				"ui-vstack",
				NoKey,
				[],
				[],
				[{ event: "label", kind: 1, policies: 0, handler: Text(|l| Relabel(l)) }],
				Unnamed,
				[
					TeaRuntime.text(m.count.to_str()),
					TeaRuntime.lazy(
						m.label,
						|| {
							if m.count > 0 and m.label == "v1" {
								crash "lazy thunk must NOT run when key is unchanged"
							}
							t_elem(
								"ui-button",
								NoKey,
								[{ name: "title", value: m.label }],
								[],
								[{ event: "click", kind: 10, policies: 0, handler: Tap(Bump) }],
								Unnamed,
								[],
							)
						},
					),
				],
			),
		subscriptions: |_| TeaRuntime.no_sub(),
	})
	d = Program.driver(prog)
	(s0, b0, w0) = (d.init)([])
	# Bump count while key "v1" stays equal -> thunk MUST NOT run (would crash)!
	(s1, b1, w1) = (d.event)(s0, b0, w0, 3, 2, [0, 0])
	# Handler inside skipped lazy subtree STILL fires on the next click!
	(s2, b2, w2) = (d.event)(s1, b1, w1, 3, 2, [0, 0])
	# Changing key to "v2" DOES run the thunk and updates the title attr!
	(s3, b3, _w3) = (d.event)(s2, b2, w2, 1, 1, "v2".to_utf8())
	s1.model.count == 1
		and s2.model.count == 2
		and s1.counters.settexts == 1
		and s1.counters.attrs == s0.counters.attrs
		and s1.counters.listens == s0.counters.listens
		and s3.counters.attrs == s0.counters.attrs + 1
		and Str.from_utf8_lossy(b3).contains("v2")
}

## `empty` mounts a COMMENT node, patches to an element, and back cleanly.
expect {
	prog = TeaRuntime.program({
		props: {},
		init: |_| (Bool.False, TeaRuntime.none()),
		update: |on, _| (!on, TeaRuntime.none()),
		view: |on|
			t_elem(
				"ui-vstack",
				NoKey,
				[],
				[],
				[{ event: "toggle", kind: 0, policies: 0, handler: Tap(Toggle) }],
				Unnamed,
				[if (on) TeaRuntime.text("shown") else TeaRuntime.empty()],
			),
		subscriptions: |_| TeaRuntime.no_sub(),
	})
	d = Program.driver(prog)
	(s0, b0, w0) = (d.init)([])
	(s1, b1, w1) = (d.event)(s0, b0, w0, 1, 1, [])
	(s2, _b2, _w2) = (d.event)(s1, b1, w1, 1, 1, [])
	s0.counters.comments == 1
		and s1.counters.textnodes == 1
		and s1.counters.removes == 1
		and s2.counters.comments == 2
		and s2.counters.removes == 2
}

## `latest` cancels prior in-flight request with same key; `cancel` cancels explicitly;
## `focus_map` resolves `Focus`/`Blur`/`ScrollIntoView` AFTER tree diffing.
expect {
	make_ask = |tag| Effect.ask(
		{
			kind: 99,
			payload: [tag],
			handles: [],
			policy: { dispose: Cancel, supersede: Cancel, keep_current: Allow, delivery: OneShot, exclusive: 0 },
			local_refusal: None,
		},
		|outcome| match outcome {
			Answered({ payload, .. }) => Ok(Str.from_utf8_lossy(payload))
			_ => Err(Fail)
		},
	)
	prog = TeaRuntime.program({
		props: {},
		init: |_| (Bool.False, TeaRuntime.latest("search", make_ask(1), |_| Got("1"))),
		update: |_, msg| match msg {
			Refetch => (Bool.True, TeaRuntime.batch([TeaRuntime.latest("search", make_ask(2), |_| Got("2")), TeaRuntime.exec(Focus("input"))]))
			Drop => (Bool.False, TeaRuntime.cancel("search"))
			Got(_) => (Bool.True, TeaRuntime.none())
		},
		view: |show_input|
			t_elem(
				"ui-vstack",
				NoKey,
				[],
				[],
				[
					{ event: "refetch", kind: 0, policies: 0, handler: Tap(Refetch) },
					{ event: "drop", kind: 0, policies: 0, handler: Tap(Drop) },
				],
				Unnamed,
				if (show_input) [t_elem("ui-textfield", NoKey, [], [], [], Named("input"), [])] else [],
			),
		subscriptions: |_| TeaRuntime.no_sub(),
	})
	d = Program.driver(prog)
	(s0, b0, w0) = (d.init)([])
	# Refetch mounts textfield (node 2) with focus name "input", cancels req 1, starts req 2, and emits REF Focus(2)!
	(s1, b1, w1) = (d.event)(s0, b0, w0, 1, 1, [])
	# Drop cancels req 2!
	(s2, b2, _w2) = (d.event)(s1, b1, w1, 1, 2, [])
	has_opcode_bytes(b1, ServiceWire.put_u64([14], 1))
		and has_opcode_bytes(b1, ServiceWire.put_u32([18, 1], 2))
		and has_opcode_bytes(b2, ServiceWire.put_u64([14], 2))
		and s0.counters.fx_issued == 1
		and s1.counters.fx_cancelled == 1
		and s1.counters.fx_issued == 2
		and s2.counters.fx_cancelled == 2
		and s2.pending_fx.is_empty()
}

## `send_with_progress` decodes non-final tag-26 progress frames without retiring the request.
expect {
	dl_ask = Effect.ask(
		{
			kind: 88,
			payload: [],
			handles: [],
			policy: { dispose: Keep, supersede: Cancel, keep_current: Allow, delivery: OneShotWithProgress, exclusive: 0 },
			local_refusal: None,
		},
		|outcome| match outcome {
			Answered({ payload, .. }) => Ok(Str.from_utf8_lossy(payload))
			_ => Err(Fail)
		},
	)
	prog = TeaRuntime.program({
		props: {},
		init: |_| (
			"start",
			TeaRuntime.send_with_progress(
				dl_ask,
				{
					every_ms: 50,
					on_progress: |{ done, total }| match total {
						Known(t) => Prog("${done.to_str()}/${t.to_str()}")
						Unknown => Prog(done.to_str())
					},
					on_result: |res| match res {
						Ok(s) => Done(s)
						Err(_) => Done("err")
					},
				},
			),
		),
		update: |_, msg| match msg {
			Prog(s) => (s, TeaRuntime.none())
			Done(s) => ("done:${s}", TeaRuntime.none())
		},
		view: |s| TeaRuntime.text(s),
		subscriptions: |_| TeaRuntime.no_sub(),
	})
	d = Program.driver(prog)
	(s0, b0, w0) = (d.init)([])
	# Non-final tag-26 transfer progress record: 32, ended=0, tag=26, handles=0, len=18, dir=2, done=50, flag=1, total=100
	prog_body = ServiceWire.put_u64(ServiceWire.put_u64([2.U8], 50).append(1), 100)
	prog_record = ServiceWire.put_u32([32, 0, 26, 0, 0, 0, 0, 0], 18).concat(prog_body)
	c1 = (d.collect)(s0, 1, prog_record, [])
	(s1, b1, w1) = (d.settle)(c1, b0, w0)
	# Final answer retires the request!
	final_record = ServiceWire.put_u32([32, 1, 9, 0, 0, 0, 0, 0], 2).concat("ok".to_utf8())
	c2 = (d.collect)(s1, 1, final_record, [])
	(s2, _b2, _w2) = (d.settle)(c2, b1, w1)
	s1.model == "50/100"
		and s1.pending_fx.len() == 1
		and s2.model == "done:ok"
		and s2.pending_fx.is_empty()
}

## `Sub` diffing + `GuardLeave` (emits GUARD 25 only when effective Bool changes) +
## `collect` batching (multiple answers update model; `settle` diffs ONCE).
expect {
	interval_ask = |ms| Effect.ask(
		{
			kind: 4,
			payload: ServiceWire.put_u32([], ms),
			handles: [],
			policy: { dispose: Cancel, supersede: Cancel, keep_current: Allow, delivery: Subscription, exclusive: 0 },
			local_refusal: None,
		},
		|outcome| match outcome {
			Answered({ tag: 5, payload, .. }) => ServiceWire.get_i64(payload, 0)
			_ => Err(Fail)
		},
	)
	prog = TeaRuntime.program({
		props: {},
		init: |_| ({ ticks: 0.U64, running: Bool.True }, TeaRuntime.none()),
		update: |m, Tick| ({ ticks: m.ticks + 1, running: m.ticks + 1 < 2 }, TeaRuntime.none()),
		view: |m| TeaRuntime.text("ticks=${m.ticks.to_str()}"),
		subscriptions: |m|
			if m.running {
				TeaRuntime.subs([TeaRuntime.listen("clk", interval_ask(47), |_| Tick), TeaRuntime.guard_leave(Bool.True)])
			} else {
				TeaRuntime.no_sub()
			},
	})
	d = Program.driver(prog)
	(s0, b0, w0) = (d.init)([])
	tick_rec = |ms| ServiceWire.put_i64([32, 0, 5, 0, 0, 0, 0, 0, 8, 0, 0, 0], ms)
	c1 = (d.collect)(s0, 1, tick_rec(100), [])
	c2 = (d.collect)(c1, 1, tick_rec(147), [])
	(s1, b1, _w1) = (d.settle)(c2, b0, w0)
	s0.guard_on
		and s0.counters.guards == 1
		and c1.model.ticks == 1
		and c1.counters.settexts == 0
		and c2.model.ticks == 2
		and c2.counters.settexts == 0
		and s1.counters.settexts == 1
		and s1.counters.fx_cancelled == 1
		and s1.counters.guards == 2
		and !s1.guard_on
		and s1.active_subs.is_empty()
		and Str.from_utf8_lossy(b1).contains("ticks=2")
}

## `Environment.snapshot` declarations are attached in `collect` and validated identically to ProgramCore.
expect {
	props : Boot.ProgramProps
	props = { media: ["(color)"], storage_keys: ["theme"], session_keys: ["draft"] }
	prog = TeaRuntime.program({
		props,
		init: |_| (
			"waiting",
			TeaRuntime.send(
				Environment.snapshot({}),
				|res| match res {
					Ok(fresh) => Got(fresh.storage.fold("", |text, (k, v)| "${text}${k}=${v}"))
					Err(_) => Got("err")
				},
			),
		),
		update: |_, Got(s)| (s, TeaRuntime.none()),
		view: |s| TeaRuntime.text(s),
		subscriptions: |_| TeaRuntime.no_sub(),
	})
	facts : Boot.Facts
	facts = { url: "/", now_ms: 1, seed: 2, media: [("(color)", Bool.True)], storage: [("theme", "dark")], session: [] }
	body = Boot.write_snapshot(facts)
	answer = ServiceWire.put_u32([32, 1, 31, 0, 0, 0, 0, 0], body.len().to_u32_wrap()).concat(body)
	d = Program.driver(prog)
	(s0, b0, w0) = (d.init)([])
	c1 = (d.collect)(s0, 1, answer, [])
	(s1, _b1, _w1) = (d.settle)(c1, b0, w0)
	s1.model == "theme=dark"
}

## Inbound payload decoders match roc-signals Core.roc wire formats (Click, Key, Bool, Size, Pointer, Gesture, PageGesture, Files, DragOut).
expect {
	click_ok = match decode_event_payload(Click(|c| c), ServiceWire.put_str(ServiceWire.put_str([3, 1], "https://x"), "_blank").append(0)) {
		Ok({ ctrl: Bool.True, alt: Bool.True, shift: Bool.False, meta: Bool.False, link: Link({ href: "https://x", target: "_blank", download: Bool.False }) }) => Bool.True
		_ => Bool.False
	}
	bool_ok = decode_event_payload(Bool(|b| b), [1]) == Ok(Bool.True) and decode_event_payload(Bool(|b| b), [0]) == Ok(Bool.False)
	size_ok = decode_event_payload(Size(|s| s), ServiceWire.put_u32(ServiceWire.put_u32([], 800), 600)) == Ok({ width: 800, height: 600 })
	# Build valid key payload: flags=1(ctrl), key="a", code="KeyA", heard=17(ctrl|primary), heard_key="a"
	real_key_bytes = ServiceWire.put_str(ServiceWire.put_str(ServiceWire.put_str([1], "a"), "KeyA").append(17), "a")
	key_ok = match decode_event_payload(Key(|k| k), real_key_bytes) {
		Ok({ key: "a", code: "KeyA", ctrl: Bool.True, alt: Bool.False, shift: Bool.False, meta: Bool.False, repeat: Bool.False, composing: Bool.False, .. }) => Bool.True
		_ => Bool.False
	}
	ptr_bytes = ServiceWire.put_str([7, 0, 0, 0, 0, 1, 1, 0, 1, 1, 1, 100, 0, 200, 0], "canvas")
	ptr_ok = match decode_event_payload(Pointer(|p| p), ptr_bytes) {
		Ok({ id: 7, kind: Mouse, button: Main, buttons: 1, modifiers: { shift: Bool.True, ctrl: Bool.False, alt: Bool.False, meta: Bool.False }, primary: Bool.True, at: In({ zone: "canvas", x: 100, y: 200 }) }) => Bool.True
		_ => Bool.False
	}
	gest_ok = match decode_event_payload(PageGesture(|pg| pg), "3 1 only 9 120".to_utf8()) {
		Ok({ asked: { number: 3, order: 1, gesture: Only(9) }, row: Row(120) }) => Bool.True
		_ => Bool.False
	}
	files_ok = match decode_handles_payload(Files(|r| r.refused), [0, 0, 0, 0, 2, 0, 0, 0], []) {
		Ok(2) => Bool.True
		_ => Bool.False
	}
	drag_token = Box.box(0x1005b0001.U64)
	drag_ok = match decode_handles_payload(DragOut(|d| d.lift), ServiceWire.put_u64([], 42), [drag_token]) {
		Ok(42) => Bool.True
		_ => Bool.False
	}
	click_ok and bool_ok and size_ok and key_ok and ptr_ok and gest_ok and files_ok and drag_ok
}

## Live Signals-inside-TEA island: mounts a real EngineHost store program with `with_root_ingress`
## inside a `TeaRuntime.program`, pushes TEA props -> Signals, routes click inside island,
## receives `on_emit` Signals -> TEA msg, updates TEA model, and unmounts cleanly!
IslandTestTag := [TeaIslandTest]

island_test_store = Engine.store(
	IslandTestTag.TeaIslandTest,
	{
		label: Engine.cell("init"),
		emit: Engine.outbox_cell({}),
	}.Engine.Cells,
)

island_test_cells : {
	label : Engine.Cell(_, Str),
	emit : Engine.OutboxCell(_, Str),
}
island_test_cells = island_test_store.cells()

expect {
	raw_island = EngineHost.program_raw_store(
		{},
		|_| {
			start: island_test_store.sending([
				island_test_cells.emit.sent_by(
					Engine.on_post(
						|msg| [Engine.command(EngineHost.service_command({ kind: TeaRuntime.island_emit_kind, payload: msg.to_utf8(), handles: [] }))],
						Engine.ignore({}),
					),
				),
			]),
			view: Engine.element(
				"ui-vstack",
				[],
				[
					Engine.element(
						"ui-button",
						[
							Engine.on_click(
								Engine.handle_by(island_test_cells.label.signal(), |lbl, _| [island_test_cells.emit.post("from:${lbl}")]),
							),
						],
						[Engine.text_s(island_test_cells.label.signal())],
					),
				],
			),
		},
	)
	island_prog = EngineHost.with_root_ingress(
		raw_island,
		{
			expect_initial: Bool.False,
			decode: |_phase, bytes, _handles| Ok(Str.from_utf8_lossy(bytes)),
			handler: Engine.handle(|text| [island_test_cells.label.set(text)]),
		},
	)
	mount_fn = TeaRuntime.island_from_engine(island_prog)

	tea_prog = TeaRuntime.program({
		props: {},
		init: |_| ({ prop: "hello", heard: "", show: Bool.True }, TeaRuntime.none()),
		update: |m, msg| match msg {
			SetProp(p) => ({ ..m, prop: p }, TeaRuntime.none())
			Heard(h) => ({ ..m, heard: h }, TeaRuntime.none())
			Hide => ({ ..m, show: Bool.False }, TeaRuntime.none())
		},
		view: |m|
			t_elem(
				"ui-vstack",
				NoKey,
				[],
				[],
				[
					{ event: "prop", kind: 1, policies: 0, handler: Text(|p| SetProp(p)) },
					{ event: "hide", kind: 0, policies: 0, handler: Tap(Hide) },
				],
				Unnamed,
				if m.show {
					[
						TeaRuntime.text(m.heard),
						TeaRuntime.island({ key: "counter-island", props: m.prop.to_utf8(), mount: mount_fn, on_emit: |b| Heard(Str.from_utf8_lossy(b)) }),
					]
				} else {
					[]
				},
			),
		subscriptions: |_| TeaRuntime.no_sub(),
	})

	d = Program.driver(tea_prog)
	# 1. Mount TEA + island (node 1 = root, node 2 = heard text, node 3 = island placeholder, slot 1 -> island nodes start at 1_048_577).
	(s0, b0, w0) = (d.init)([])
	# 2. Push new prop "world" from TEA -> Signals island via deliver_ingress!
	(s1, b1, w1) = (d.event)(s0, b0, w0, 1, 1, "world".to_utf8())
	# 3. Click the island's button (node 1_048_576 + 2 = 1_048_578, handler 0) -> island emits "from:world" -> TEA updates heard!
	(s2, b2, w2) = (d.event)(s1, b1, w1, island_node_stride + 2, 0, [0, 0])
	# 4. Hide island -> removes island from state.islands!
	(s3, _b3, _w3) = (d.event)(s2, b2, w2, 1, 2, [])
	s0.islands.len() == 1
		and Str.from_utf8_lossy(b0).contains("hello")
		and Str.from_utf8_lossy(b1).contains("world")
		and s2.model.heard == "from:world"
		and Str.from_utf8_lossy(b2).contains("from:world")
		and s3.islands.is_empty()
}

## Changing a `lazy` memo key diffs its inner node in place without creating elements,
## while keeping the key equal skips the thunk and emits zero bytes.
expect {
	prog = TeaRuntime.program({
		props: {},
		init: |_| ("a", TeaRuntime.none()),
		update: |_, next| (next, TeaRuntime.none()),
		view: |label|
			t_elem(
				"ui-vstack",
				NoKey,
				[],
				[],
				[{ event: "set", kind: 1, policies: 0, handler: Text(|s| s) }],
				Unnamed,
				[TeaRuntime.lazy(label, || t_elem("ui-text", NoKey, [], [], [], Unnamed, [TeaRuntime.text(label)]))],
			),
		subscriptions: |_| TeaRuntime.no_sub(),
	})
	d = Program.driver(prog)
	(s0, b0, w0) = (d.init)([])
	elems0 = s0.counters.elems
	(s1, b1, w1) = (d.event)(s0, b0, w0, 1, 1, "a".to_utf8())
	(s2, _b2, _w2) = (d.event)(s1, b1, w1, 1, 1, "b".to_utf8())
	b1.is_empty()
		and s2.counters.elems == elems0
		and s2.counters.removes == 0
		and s2.counters.settexts == 1
}

## Replacing a node with a different tag emits REMOVE before the replacement ELEM
## so the host's FocusSuccession can transfer focus and active IME text.
expect {
	prog = TeaRuntime.program({
		props: {},
		init: |_| (Bool.True, TeaRuntime.none()),
		update: |flag, _| (!flag, TeaRuntime.none()),
		view: |flag|
			t_elem(
				"ui-vstack",
				NoKey,
				[],
				[],
				[{ event: "flip", kind: 0, policies: 0, handler: Tap({}) }],
				Unnamed,
				[
					if (flag) t_elem("ui-switch", NoKey, [], [], [], Unnamed, []) else t_elem("ui-checkbox", NoKey, [], [], [], Unnamed, []),
					t_elem("ui-text", NoKey, [], [], [], Unnamed, [TeaRuntime.text("tail")]),
				],
			),
		subscriptions: |_| TeaRuntime.no_sub(),
	})
	d = Program.driver(prog)
	(s0, b0, w0) = (d.init)([])
	(_s1, b1, _w1) = (d.event)(s0, b0, w0, 1, 1, [])
	# Batch header is byte 0 (flags = 0); first opcode in b1 MUST be 5 (REMOVE), followed later by 8 (ELEM).
	b1.get(0) == Ok(0)
		and b1.get(1) == Ok(5)
		and b1.get(6) == Ok(8)
}

## `fragment` splices multiple keyed siblings directly into their parent element without a wrapper node.
expect {
	prog = TeaRuntime.program({
		props: {},
		init: |_| (["a", "b"], TeaRuntime.none()),
		update: |_, next| (next, TeaRuntime.none()),
		view: |items|
			t_elem(
				"ui-scroll",
				NoKey,
				[],
				[],
				[{ event: "flip", kind: 0, policies: 0, handler: Tap(["b", "a"]) }],
				Unnamed,
				[TeaRuntime.fragment(items.map(|k| TeaRuntime.keyed(k, t_elem("ui-text", NoKey, [], [], [], Unnamed, [TeaRuntime.text(k)]))))],
			),
		subscriptions: |_| TeaRuntime.no_sub(),
	})
	d = Program.driver(prog)
	(s0, b0, w0) = (d.init)([])
	(s1, _b1, _w1) = (d.event)(s0, b0, w0, 1, 1, [])
	# Root ui-scroll (1) + two direct ui-text children (2) = 3 elems total; reordering emits 1 MOVE and 0 new elems.
	s0.counters.elems == 3
		and s1.counters.elems == 3
		and s1.counters.moves == 1
}

## Nested `Tea.batch` executes commands in strict left-to-right DFS order.
expect {
	prog = TeaRuntime.program({
		props: {},
		init: |_| (
			[],
			TeaRuntime.batch([
				TeaRuntime.batch([
					TeaRuntime.send(Effect.again({}), |_| "a"),
					TeaRuntime.send(Effect.again({}), |_| "b"),
				]),
				TeaRuntime.send(Effect.again({}), |_| "c"),
			]),
		),
		update: |log, item| (log.append(item), TeaRuntime.none()),
		view: |_| TeaRuntime.empty(),
		subscriptions: |_| TeaRuntime.no_sub(),
	})
	d = Program.driver(prog)
	(s0, _b0, _w0) = (d.init)([])
	s0.model == ["a", "b", "c"]
}

## Non-final transfer progress increments work-record counter 47 (`effects_progress`).
expect {
	policy : EngineHost.ServicePolicy
	policy = { dispose: Keep, supersede: Cancel, keep_current: Allow, delivery: OneShotWithProgress, exclusive: 0 }
	ask = Effect.ask({ kind: 1, payload: [], handles: [], policy, local_refusal: None }, |_| Ok({}))
	prog = TeaRuntime.program({
		props: {},
		init: |_| (0.U64, TeaRuntime.send_with_progress(ask, { every_ms: 50, on_progress: |p| p.done, on_result: |_| 999 })),
		update: |_, next| (next, TeaRuntime.none()),
		view: |_| TeaRuntime.empty(),
		subscriptions: |_| TeaRuntime.no_sub(),
	})
	d = Program.driver(prog)
	(s0, b0, w0) = (d.init)([])
	# Non-final transfer progress frame: header (ended=0, tag=26, handles=0, len=18) + body (dir=1, done=42, known=1, total=100).
	progress_rec = [0, 0, 26, 0, 0, 0, 0, 0, 18, 0, 0, 0, 1]
		|> ServiceWire.put_u64(42)
		|> List.append(1)
		|> ServiceWire.put_u64(100)
	s1 = (d.collect)(s0, 1, progress_rec, [])
	(s2, _b2, w2) = (d.settle)(s1, b0, w0)
	# Counter 47 sits at byte offset 4 + 8 * 47 = 380 in the work record.
	s2.model == 42 and s2.counters.fx_progress == 1 and w2.get(4 + 8 * 47) == Ok(1)
}
