## Bounded undo/redo history backed by a fixed-capacity ring buffer.
##
## Pushing onto a full stack overwrites the oldest slot in place (`O(1)`
## worst-case when unique) and clears the redo tail. `max_depth` defaults to
## `100` and is clamped to at least `1`.
FormsHistory := [].{

	## Configuration for creating a new [UndoStack].
	UndoConfig := { max_depth : U64 ?? 100 }

	## Label describing the next undo action, if any.
	UndoLabel : [NothingToUndo, Label(Str)]

	## Label describing the next redo action, if any.
	RedoLabel : [NothingToRedo, Label(Str)]

	## Bounded undo/redo history holding snapshots of `s`.
	UndoStack(s) :: {
		snapshots : List(Snapshot(s)),
		start : U64,
		past_len : U64,
		limit : U64,
		future : List(Snapshot(s)),
		current : s,
		current_rev : U64,
		saved_rev : U64,
		next_rev : U64,
	}.{
		is_eq : UndoStack(s), UndoStack(s) -> Bool
			where [s.is_eq : s, s -> Bool]
		is_eq = |a, b|
			a.limit == b.limit
				and a.current_rev == b.current_rev
				and a.saved_rev == b.saved_rev
				and a.next_rev == b.next_rev
				and a.current == b.current
				and logical_past(a) == logical_past(b)
				and a.future == b.future

		to_hash : UndoStack(s), Hasher -> Hasher
			where [s.to_hash : s, Hasher -> Hasher]
		to_hash = |stack, hasher| {
			h0 = stack.limit.to_hash(hasher)
			h1 = stack.current_rev.to_hash(h0)
			h2 = stack.saved_rev.to_hash(h1)
			h3 = stack.next_rev.to_hash(h2)
			h4 = stack.current.to_hash(h3)
			h5 = logical_past(stack).to_hash(h4)
			stack.future.to_hash(h5)
		}

		## Create a clean history starting at `initial` with `max_depth` clamped to `>= 1`.
		new : s, UndoConfig -> UndoStack(s)
		new = |initial, { max_depth: requested }| {
			cap = U64.max(1, requested)
			UndoStack.(
				{
					snapshots: [],
					start: 0,
					past_len: 0,
					limit: cap,
					future: [],
					current: initial,
					current_rev: 0,
					saved_rev: 0,
					next_rev: 1,
				},
			)
		}

		## Record `value` as the new current state with action `label`, clearing the redo tail.
		push : UndoStack(s), { value : s, label : Str } -> UndoStack(s)
		push = |UndoStack.({ snapshots, start, past_len, limit, current: cur, current_rev, saved_rev, next_rev, .. }), { value, label }| {
			snapshot = Snapshot.({ value: cur, rev: current_rev, label })
			(next_snapshots, next_start, next_len) = ring_push(snapshots, start, past_len, limit, snapshot)
			UndoStack.(
				{
					snapshots: next_snapshots,
					start: next_start,
					past_len: next_len,
					limit,
					future: [],
					current: value,
					current_rev: next_rev,
					saved_rev,
					next_rev: next_rev + 1,
				},
			)
		}

		## Merge `value` into the latest undo step when `label` matches and the redo tail is empty.
		##
		## Otherwise behaves identically to [UndoStack.push].
		push_coalesced : UndoStack(s), { value : s, label : Str } -> UndoStack(s)
		push_coalesced = |stack, { value, label }| {
			can_merge = stack.future.is_empty() and match top_past(stack) {
				Ok(Snapshot.({ label: prev_label, .. })) => prev_label == label
				Err(_) => Bool.False
			}
			if can_merge {
				UndoStack.(
					{
						snapshots: stack.snapshots,
						start: stack.start,
						past_len: stack.past_len,
						limit: stack.limit,
						future: stack.future,
						current: value,
						current_rev: stack.next_rev,
						saved_rev: stack.saved_rev,
						next_rev: stack.next_rev + 1,
					},
				)
			} else {
				stack.push({ value, label })
			}
		}

		## Step backward one snapshot, moving the current state onto the redo stack.
		undo : UndoStack(s) -> UndoStack(s)
		undo = |UndoStack.({ snapshots, start, past_len, limit, future, current: cur, current_rev, saved_rev, next_rev })| {
			if past_len == 0 {
				return UndoStack.({ snapshots, start, past_len, limit, future, current: cur, current_rev, saved_rev, next_rev })
			}
			newest_idx = (start + past_len - 1) % limit
			prev = snapshots.get(newest_idx) ?? crash "FormsHistory.undo: ring index out of bounds"
			Snapshot.({ value: prev_value, rev: prev_rev, label }) = prev
			pushed_future = future.append(Snapshot.({ value: cur, rev: current_rev, label }))
			UndoStack.(
				{
					snapshots,
					start,
					past_len: past_len - 1,
					limit,
					future: pushed_future,
					current: prev_value,
					current_rev: prev_rev,
					saved_rev,
					next_rev,
				},
			)
		}

		## Step forward one snapshot, moving the current state back onto the undo stack.
		redo : UndoStack(s) -> UndoStack(s)
		redo = |UndoStack.({ snapshots, start, past_len, limit, future, current: cur, current_rev, saved_rev, next_rev })| {
			match future.last() {
				Err(_) => UndoStack.({ snapshots, start, past_len, limit, future, current: cur, current_rev, saved_rev, next_rev })
				Ok(Snapshot.({ value: next_value, rev: next_rev_val, label })) => {
					snapshot = Snapshot.({ value: cur, rev: current_rev, label })
					(next_snapshots, next_start, next_len) = ring_push(snapshots, start, past_len, limit, snapshot)
					UndoStack.(
						{
							snapshots: next_snapshots,
							start: next_start,
							past_len: next_len,
							limit,
							future: future.drop_last(1),
							current: next_value,
							current_rev: next_rev_val,
							saved_rev,
							next_rev,
						},
					)
				}
			}
		}

		## Mark the current revision as saved so [UndoStack.is_dirty] becomes `Bool.False`.
		mark_saved : UndoStack(s) -> UndoStack(s)
		mark_saved = |stack| UndoStack.(
			{
				snapshots: stack.snapshots,
				start: stack.start,
				past_len: stack.past_len,
				limit: stack.limit,
				future: stack.future,
				current: stack.current,
				current_rev: stack.current_rev,
				saved_rev: stack.current_rev,
				next_rev: stack.next_rev,
			},
		)

		## Reset the history to `initial` while preserving `max_depth`.
		clear : UndoStack(s), s -> UndoStack(s)
		clear = |stack, initial| UndoStack.(
			{
				snapshots: [],
				start: 0,
				past_len: 0,
				limit: stack.limit,
				future: [],
				current: initial,
				current_rev: 0,
				saved_rev: 0,
				next_rev: 1,
			},
		)

		## Read the current snapshot.
		current : UndoStack(s) -> s
		current = |stack| stack.current

		## Whether the active revision differs from the saved revision.
		is_dirty : UndoStack(s) -> Bool
		is_dirty = |stack| stack.current_rev != stack.saved_rev

		## Whether at least one undo step is available.
		can_undo : UndoStack(s) -> Bool
		can_undo = |stack| stack.past_len > 0

		## Whether at least one redo step is available.
		can_redo : UndoStack(s) -> Bool
		can_redo = |stack| !stack.future.is_empty()

		## Label of the next action to undo, or `NothingToUndo`.
		undo_label : UndoStack(s) -> UndoLabel
		undo_label = |stack| match top_past(stack) {
			Ok(Snapshot.({ label, .. })) => Label(label)
			Err(_) => NothingToUndo
		}

		## Label of the next action to redo, or `NothingToRedo`.
		redo_label : UndoStack(s) -> RedoLabel
		redo_label = |stack| match stack.future.last() {
			Ok(Snapshot.({ label, .. })) => Label(label)
			Err(_) => NothingToRedo
		}

		## Number of available undo entries (never exceeds [UndoStack.max_depth]).
		undo_count : UndoStack(s) -> U64
		undo_count = |stack| stack.past_len

		## Number of available redo entries.
		redo_count : UndoStack(s) -> U64
		redo_count = |stack| stack.future.len()

		## Configured capacity ceiling (always at least `1`).
		max_depth : UndoStack(s) -> U64
		max_depth = |stack| stack.limit

		## Monotonic revision identifier of the active snapshot.
		revision : UndoStack(s) -> U64
		revision = |stack| stack.current_rev

		## Revision identifier last passed to [UndoStack.mark_saved].
		saved_revision : UndoStack(s) -> U64
		saved_revision = |stack| stack.saved_rev
	}
}

Snapshot(s) :: { value : s, rev : U64, label : Str }.{
	is_eq : _
	to_hash : _
}

top_past : FormsHistory.UndoStack(s) -> Try(Snapshot(s), [Empty])
top_past = |FormsHistory.UndoStack.({ snapshots, start, past_len, limit, .. })| {
	if past_len == 0 {
		return Err(Empty)
	}
	idx = (start + past_len - 1) % limit
	snapshots.get(idx).map_err(|_| Empty)
}

logical_past : FormsHistory.UndoStack(s) -> List(Snapshot(s))
logical_past = |FormsHistory.UndoStack.({ snapshots, start, past_len, limit, .. })| {
	var $out = List.with_capacity(past_len)
	var $offset = 0.U64
	while $offset < past_len {
		idx = (start + $offset) % limit
		match snapshots.get(idx) {
			Ok(snapshot) => {
				$out = $out.append(snapshot)
			}
			Err(_) => crash "FormsHistory.logical_past: ring index out of bounds"
		}
		$offset = $offset + 1
	}
	$out
}

ring_push : List(Snapshot(s)), U64, U64, U64, Snapshot(s) -> (List(Snapshot(s)), U64, U64)
ring_push = |snapshots, start, past_len, limit, snapshot| {
	if past_len == limit {
		next_snapshots = snapshots.set(start, snapshot) ?? crash "FormsHistory.ring_push: eviction index out of bounds"
		next_start = (start + 1) % limit
		(next_snapshots, next_start, past_len)
	} else {
		write_idx = (start + past_len) % limit
		if snapshots.len() < limit and start == 0 and past_len == snapshots.len() {
			(snapshots.append(snapshot), start, past_len + 1)
		} else if write_idx < snapshots.len() {
			next_snapshots = snapshots.set(write_idx, snapshot) ?? crash "FormsHistory.ring_push: overwrite index out of bounds"
			(next_snapshots, start, past_len + 1)
		} else {
			(snapshots.append(snapshot), start, past_len + 1)
		}
	}
}

## A new UndoStack defaults to max_depth 100, starts clean, and reports empty labels.
expect {
	s0 = FormsHistory.UndoStack.new("a", {})
	s0.max_depth() == 100 and !s0.is_dirty() and s0.undo_label() == NothingToUndo and s0.redo_label() == NothingToRedo
}

## max_depth is clamped to at least 1 and evicts the oldest snapshot on overflow while undo/redo work.
expect {
	s0 = FormsHistory.UndoStack.new("a", { max_depth: 0 })
	s1 = s0.push({ value: "b", label: "first" })
	s2 = s1.push({ value: "c", label: "second" })
	s0.max_depth() == 1
		and s2.undo_count() == 1
		and s2.current() == "c"
		and s2.undo_label() == Label("second")
		and s2.undo().current() == "b"
		and s2.undo().redo().current() == "c"
}

## push_coalesced merges consecutive matching labels and starts a new snapshot when the label changes.
expect {
	s0 = FormsHistory.UndoStack.new("a", { max_depth: 3 })
	s1 = s0.push({ value: "b", label: "type" })
	s2 = s1.push_coalesced({ value: "bc", label: "type" })
	s3 = s2.push_coalesced({ value: "bcd", label: "paste" })
	s2.undo_count() == 1
		and s2.undo().current() == "a"
		and s3.undo_count() == 2
		and s3.undo().current() == "bc"
}

## mark_saved tracks dirty state across undo/redo, push clears redo, and clear resets history.
expect {
	s0 = FormsHistory.UndoStack.new("v0", { max_depth: 4 })
	s1 = s0.push({ value: "v1", label: "e1" }).mark_saved()
	s2 = s1.undo()
	s3 = s2.redo()
	s4 = s2.push({ value: "v2", label: "e2" })
	!s1.is_dirty()
		and s2.is_dirty()
		and !s3.is_dirty()
		and s4.is_dirty()
		and s4.redo_count() == 0
		and !s4.clear("fresh").is_dirty()
		and s4.clear("fresh").undo_count() == 0
}

## Equal logical stacks with different ring-buffer backing lengths compare equal and hash identically.
expect {
	a = FormsHistory.UndoStack.new("a", { max_depth: 3 })
		.push({ value: "b", label: "e" })
		.push({ value: "c", label: "e" })
		.undo()
		.undo()
		.push({ value: "d", label: "e" })
	b = FormsHistory.UndoStack.new("a", { max_depth: 3 })
		.push({ value: "x", label: "e" })
		.push_coalesced({ value: "y", label: "e" })
		.push_coalesced({ value: "d", label: "e" })
	a == b and Set.from_list([a, b]).len() == 1
}
