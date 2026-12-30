import engine.Engine as Upstream
import Effect

## Signals effect-site wrappers accepting platform [Effect.Ask] and [Effect.Command].
## Re-exported onto `Signals` through `scripts/src/Facade.roc`.
SignalsEffects := [].{

	## Run cleanup commands when a site leaves the page.
	on_cleanup : Str, Upstream.Signal(ctx, a), (a -> List(Effect.Command)) -> Upstream.Elem(ctx)
	on_cleanup = |name, v, plan| Upstream.on_cleanup(name, v, |a| plan(a).map(Effect.to_engine_command))

	## Issue the asks `plan` returns whenever `v` changes, keeping prior answers.
	watch : Upstream.Signal(ctx, a), (a -> List(Effect.Ask(output, error))), Upstream.Reaction(ctx, a, Try(output, error)) -> Upstream.Elem(ctx)
		where [a.is_eq : a, a -> Bool]
	watch = |v, plan, reaction| Upstream.watch(v, |a| plan(a).map(Effect.to_engine_ask), reaction)

	## Watch `v`, cancelling only requests that leave the current plan.
	keep_current : Upstream.Signal(ctx, a), (a -> List(Effect.Ask(output, error))), Upstream.Reaction(ctx, a, Try(output, error)) -> Upstream.Elem(ctx)
		where [a.is_eq : a, a -> Bool]
	keep_current = |v, plan, reaction| Upstream.keep_current(v, |a| plan(a).map(Effect.to_engine_ask), reaction)

	## Watch `v` after mount, issuing asks only on subsequent changes.
	watch_changes : Upstream.Signal(ctx, a), (a -> List(Effect.Ask(output, error))), Upstream.Reaction(ctx, a, Try(output, error)) -> Upstream.Elem(ctx)
		where [a.is_eq : a, a -> Bool]
	watch_changes = |v, plan, reaction| Upstream.watch_changes(v, |a| plan(a).map(Effect.to_engine_ask), reaction)

	## Watch `v`, cancelling previous in-flight asks whenever `v` changes.
	watch_latest : Upstream.Signal(ctx, a), (a -> List(Effect.Ask(output, error))), Upstream.Reaction(ctx, a, Try(output, error)) -> Upstream.Elem(ctx)
		where [a.is_eq : a, a -> Bool]
	watch_latest = |v, plan, reaction| Upstream.watch_latest(v, |a| plan(a).map(Effect.to_engine_ask), reaction)

	## Hold local async state driven by `input`, `pending`, `plan` and `resolve`.
	resource : Upstream.Signal(ctx, a), { init : s, pending : (s, a -> s), plan : (a -> List(Effect.Ask(output, error))), resolve : (s, a, Try(output, error) -> s) }, (Upstream.Signal(Upstream.In(ctx, s), s) -> Upstream.Elem(Upstream.In(ctx, s))) -> Upstream.Elem(ctx)
		where [a.is_eq : a, a -> Bool, s.is_eq : s, s -> Bool]
	resource = |input, cfg, body| Upstream.resource(input, { init: cfg.init, pending: cfg.pending, plan: |a| (cfg.plan)(a).map(Effect.to_engine_ask), resolve: cfg.resolve }, body)

	## Gather answers for each item in `inputs` as one local signal.
	gather : (input -> Effect.Ask(output, error)), Upstream.Signal(ctx, List(input)), (Upstream.Signal(Upstream.In(ctx, Upstream.Gathered(output, error)), Upstream.Gathered(output, error)) -> Upstream.Elem(Upstream.In(ctx, Upstream.Gathered(output, error)))) -> Upstream.Elem(ctx)
		where [input.is_eq : input, input -> Bool, output.is_eq : output, output -> Bool, error.is_eq : error, error -> Bool]
	gather = |make, inputs, body| Upstream.gather(|input| Effect.to_engine_ask(make(input)), inputs, body)

	## Send every item posted to an outbox cell through `plan` and handle answers with `reaction`.
	on_post : (a -> List(Effect.Ask(output, error))), Upstream.Reaction(ctx, a, Try(output, error)) -> Upstream.Sender(ctx, a)
	on_post = |plan, reaction| Upstream.on_post(|a| plan(a).map(Effect.to_engine_ask), reaction)

	## As `on_post`, also reading `reading` when each item is posted.
	on_post_by : Upstream.Signal(ctx, reading), (reading, item -> List(Effect.Ask(output, error))), Upstream.Reaction(ctx, item, Try(output, error)) -> Upstream.Sender(ctx, item)
	on_post_by = |reading, plan, reaction| Upstream.on_post_by(reading, |r, item| plan(r, item).map(Effect.to_engine_ask), reaction)
}
